import os
from unittest.mock import patch

from rest_framework import status
from rest_framework.test import APITestCase

from apps.inventario.models import Area, CategoriaMaterial, Material
from apps.inventario.models_lotes import Lote
from apps.usuarios.models import Rol, Usuario, UsuarioRol, invalidar_cache_permisos
from apps.usuarios.seeds import cargar_seeds_roles_y_permisos
from apps.usuarios.tokens import generar_tokens_para_usuario


class CronYMaterialEditorTestCase(APITestCase):
    def setUp(self):
        cargar_seeds_roles_y_permisos()
        self.admin = Usuario.objects.create_user(
            username='admin_editor',
            correo_interno='admin_editor@clinica.com',
            password='Password123!',
        )
        rol_admin = Rol.objects.get(nombre='Administrador')
        UsuarioRol.objects.create(usuario=self.admin, rol=rol_admin)
        invalidar_cache_permisos(self.admin)

        self.superadmin = Usuario.objects.create_superuser(
            username='sa_cron',
            correo_interno='sa_cron@clinica.com',
            password='Password123!',
        )

        self.area = Area.objects.create(nombre='Odontología')
        self.cat1 = CategoriaMaterial.objects.create(nombre='Descartables', area=self.area)
        self.cat2 = CategoriaMaterial.objects.create(nombre='Anestesia', area=self.area)

        self.material = Material.objects.create(
            nombre='Guantes Nitrilo M',
            codigo_barras='7771234567890',
            area=self.area,
            categoria=self.cat1,
            unidad_medida='caja',
            stock_minimo=5,
        )

    def _auth_as(self, user):
        tokens = generar_tokens_para_usuario(user)
        self.client.credentials(HTTP_AUTHORIZATION=f"Bearer {tokens['access']}")

    def test_cron_revisar_alertas_rechaza_sin_autorizacion(self):
        res = self.client.post('/api/inventario/cron/revisar-alertas')
        self.assertEqual(res.status_code, status.HTTP_403_FORBIDDEN)

        self._auth_as(self.admin)
        res_admin = self.client.post('/api/inventario/cron/revisar-alertas')
        self.assertEqual(res_admin.status_code, status.HTTP_403_FORBIDDEN)

    def test_cron_revisar_alertas_autoriza_con_secret_o_superadmin(self):
        with patch('apps.inventario.tasks.revisar_alertas_inventario', return_value={'ok': True}) as mocked:
            with patch.dict(os.environ, {'CRON_SECRET': 'secreto-cron-test'}):
                res_bad = self.client.post(
                    '/api/inventario/cron/revisar-alertas',
                    HTTP_X_CRON_SECRET='incorrecto',
                )
                self.assertEqual(res_bad.status_code, status.HTTP_403_FORBIDDEN)

                res_ok = self.client.post(
                    '/api/inventario/cron/revisar-alertas',
                    HTTP_X_CRON_SECRET='secreto-cron-test',
                )
                self.assertEqual(res_ok.status_code, status.HTTP_200_OK)
                self.assertEqual(res_ok.data, {'ok': True})
                mocked.assert_called_once()

            self._auth_as(self.superadmin)
            res_sa = self.client.post('/api/inventario/cron/revisar-alertas')
            self.assertEqual(res_sa.status_code, status.HTTP_200_OK)

    def test_cron_revisar_alertas_respeta_configuracion_inactiva(self):
        from apps.notificaciones.models import ConfiguracionSistema

        ConfiguracionSistema.objects.create(alertas_inventario_activas=False)
        self._auth_as(self.superadmin)
        res = self.client.post('/api/inventario/cron/revisar-alertas')
        self.assertEqual(res.status_code, status.HTTP_200_OK)
        self.assertEqual(res.data.get('status'), 'desactivado')

    def test_editar_material_y_proteger_codigo_barras(self):
        self._auth_as(self.admin)

        # Buscar por código de barras exacto
        res_search = self.client.get('/api/inventario/materiales?codigo_barras=7771234567890')
        self.assertEqual(res_search.status_code, status.HTTP_200_OK)
        self.assertEqual(len(res_search.data), 1)
        self.assertEqual(res_search.data[0]['id'], self.material.id)

        # Editar campos permitidos incluyendo categoría
        res_patch = self.client.patch(
            f'/api/inventario/materiales/{self.material.id}',
            {
                'nombre': 'Guantes Nitrilo M Premium',
                'categoria_id': self.cat2.id,
                'unidad_medida': 'paquete',
                'stock_minimo': 12,
                'descripcion': 'Uso clínico general',
            },
            format='json',
        )
        self.assertEqual(res_patch.status_code, status.HTTP_200_OK)
        self.material.refresh_from_db()
        self.assertEqual(self.material.nombre, 'Guantes Nitrilo M Premium')
        self.assertEqual(self.material.categoria_id, self.cat2.id)
        self.assertEqual(self.material.unidad_medida, 'paquete')
        self.assertEqual(self.material.stock_minimo, 12)
        self.assertEqual(self.material.codigo_barras, '7771234567890')

    def test_eliminar_material_desactiva_si_tiene_lotes_y_borra_si_esta_vacio(self):
        self._auth_as(self.admin)

        mat_vacio = Material.objects.create(
            nombre='Material Sin Uso',
            area=self.area,
            categoria=self.cat1,
        )
        res_del_vacio = self.client.delete(f'/api/inventario/materiales/{mat_vacio.id}')
        self.assertEqual(res_del_vacio.status_code, status.HTTP_200_OK)
        self.assertFalse(Material.objects.filter(id=mat_vacio.id).exists())

        Lote.objects.create(
            material=self.material,
            codigo_lote='L-001',
            cantidad_ingresada=10,
            cantidad_disponible=10,
        )
        res_del_con_lote = self.client.delete(f'/api/inventario/materiales/{self.material.id}')
        self.assertEqual(res_del_con_lote.status_code, status.HTTP_200_OK)
        self.material.refresh_from_db()
        self.assertFalse(self.material.activo)
