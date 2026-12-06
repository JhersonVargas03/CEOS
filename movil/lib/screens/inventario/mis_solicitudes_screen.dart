import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import '../../core/errors/app_exceptions.dart';
import '../../core/theme/ceos_colors.dart';
import '../../core/theme/ceos_theme.dart';
import '../../models/inventario_models.dart';
import '../../providers/inventario_providers.dart';
import '../../providers/storage_provider.dart';
import '../../widgets/badge_estado.dart';
import '../../widgets/ceos_shimmer.dart';

enum _FiltroMisSolicitudes { todas, pendientes, aprobadas, rechazadas }

class MisSolicitudesScreen extends ConsumerStatefulWidget {
  const MisSolicitudesScreen({super.key});

  @override
  ConsumerState<MisSolicitudesScreen> createState() => _MisSolicitudesScreenState();
}

class _MisSolicitudesScreenState extends ConsumerState<MisSolicitudesScreen> {
  _FiltroMisSolicitudes _filtro = _FiltroMisSolicitudes.todas;

  Future<void> _cancelarSolicitud(BuildContext context, SolicitudModel solicitud) async {
    if (!solicitud.esPendiente) return;

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Cancelar Solicitud?'),
        content: Text('¿Seguro que deseas cancelar la solicitud de ${solicitud.cantidad} unidades de ${solicitud.materialNombre}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Volver'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: CeosColors.statusDanger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sí, Cancelar'),
          ),
        ],
      ),
    );

    if (confirmar == true) {
      try {
        final repo = ref.read(inventarioRepositoryProvider);
        await repo.cancelarSolicitud(solicitud.id);
        ref.invalidate(misSolicitudesProvider);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Solicitud cancelada.'),
              backgroundColor: CeosColors.statusSuccess,
            ),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(AppException.friendlyMessage(e)),
              backgroundColor: CeosColors.statusDanger,
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final solicitudesAsync = ref.watch(misSolicitudesProvider);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(PhosphorIconsRegular.arrowLeft),
          tooltip: 'Inicio',
          onPressed: () => context.canPop() ? context.pop() : context.go('/home'),
        ),
        title: const Text('Mis Solicitudes'),
        actions: [
          IconButton(
            icon: const Icon(PhosphorIconsRegular.plusCircle, size: 24),
            onPressed: () => context.push('/inventario/solicitar'),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async => ref.invalidate(misSolicitudesProvider),
          child: solicitudesAsync.when(
            data: (solicitudes) {
              if (solicitudes.isEmpty) {
                return LayoutBuilder(
                  builder: (context, constraints) => SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: constraints.maxHeight),
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                PhosphorIconsRegular.tray,
                                size: 48,
                                color: context.textMuted,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'No has realizado solicitudes de reposición.',
                                style: CeosTheme.heading(fontSize: 15, fontWeight: FontWeight.w600),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 16),
                              ElevatedButton.icon(
                                icon: const Icon(PhosphorIconsRegular.plusCircle),
                                label: const Text('Crear Primera Solicitud'),
                                onPressed: () => context.push('/inventario/solicitar'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }

              final filtradas = switch (_filtro) {
                _FiltroMisSolicitudes.todas => solicitudes,
                _FiltroMisSolicitudes.pendientes => solicitudes.where((s) => s.esPendiente).toList(),
                _FiltroMisSolicitudes.aprobadas =>
                  solicitudes.where((s) => s.estado.toLowerCase().contains('aprob')).toList(),
                _FiltroMisSolicitudes.rechazadas =>
                  solicitudes.where((s) => s.estado.toLowerCase().contains('rechaz')).toList(),
              };

              return Column(
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                    child: Row(
                      children: [
                        ChoiceChip(
                          label: Text('Todas (${solicitudes.length})'),
                          selected: _filtro == _FiltroMisSolicitudes.todas,
                          onSelected: (_) => setState(() => _filtro = _FiltroMisSolicitudes.todas),
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: const Text('Pendientes'),
                          selected: _filtro == _FiltroMisSolicitudes.pendientes,
                          onSelected: (_) => setState(() => _filtro = _FiltroMisSolicitudes.pendientes),
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: const Text('Aprobadas'),
                          selected: _filtro == _FiltroMisSolicitudes.aprobadas,
                          onSelected: (_) => setState(() => _filtro = _FiltroMisSolicitudes.aprobadas),
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: const Text('Rechazadas'),
                          selected: _filtro == _FiltroMisSolicitudes.rechazadas,
                          onSelected: (_) => setState(() => _filtro = _FiltroMisSolicitudes.rechazadas),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: filtradas.length,
                      itemBuilder: (context, index) {
                        final sol = filtradas[index];

                  return Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  sol.materialNombre,
                                  style: CeosTheme.heading(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              BadgeEstado(estado: sol.estado),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Cantidad: ${sol.cantidad} unidades • Motivo: ${sol.motivo}',
                            style: CeosTheme.body(
                              fontSize: 13,
                              color: context.textSecondary,
                            ),
                          ),
                          if (sol.comentario != null && sol.comentario!.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Nota: "${sol.comentario}"',
                              style: CeosTheme.body(
                                fontSize: 12,
                                color: context.textMuted,
                              ),
                            ),
                          ],
                          if (sol.comentarioResolucion != null && sol.comentarioResolucion!.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: CeosColors.statusDangerLight,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'Respuesta de inventario: ${sol.comentarioResolucion}',
                                style: CeosTheme.body(
                                  fontSize: 12,
                                  color: CeosColors.statusDanger,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                          // Acciones de Editar y Cancelar solo para solicitudes pendientes (HU-418)
                          if (sol.esPendiente) ...[
                            const Divider(height: 20),
                            Wrap(
                              alignment: WrapAlignment.end,
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                TextButton.icon(
                                  icon: const Icon(PhosphorIconsRegular.pencilSimple, size: 16),
                                  label: const Text('Editar'),
                                  onPressed: () async {
                                    await context.push('/inventario/editar-solicitud/${sol.id}');
                                    ref.invalidate(misSolicitudesProvider);
                                  },
                                ),
                                TextButton.icon(
                                  style: TextButton.styleFrom(foregroundColor: CeosColors.statusDanger),
                                  icon: const Icon(PhosphorIconsRegular.xCircle, size: 16),
                                  label: const Text('Cancelar'),
                                  onPressed: () => _cancelarSolicitud(context, sol),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
            },
            loading: () => const SkeletonListaMateriales(),
            error: (e, _) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      AppException.friendlyMessage(e),
                      textAlign: TextAlign.center,
                      style: CeosTheme.body(color: CeosColors.statusDanger),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () => ref.invalidate(misSolicitudesProvider),
                      child: const Text('Reintentar'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
