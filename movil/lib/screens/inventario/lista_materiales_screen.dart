import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import '../../core/errors/app_exceptions.dart';
import '../../core/theme/ceos_colors.dart';
import '../../core/theme/ceos_theme.dart';
import '../../models/inventario_models.dart';
import '../../providers/inventario_providers.dart';
import '../../providers/permisos_provider.dart';
import '../../providers/storage_provider.dart';
import '../../widgets/card_material.dart';
import '../../widgets/ceos_shimmer.dart';
import '../../widgets/chips_categoria.dart';
import '../../widgets/escaner_codigo_barras_modal.dart';
import '../../widgets/selector_area.dart';

enum _FiltroEstadoStock { todos, bajo, sinStock }

class ListaMaterialesScreen extends ConsumerStatefulWidget {
  const ListaMaterialesScreen({super.key});

  @override
  ConsumerState<ListaMaterialesScreen> createState() => _ListaMaterialesScreenState();
}

class _ListaMaterialesScreenState extends ConsumerState<ListaMaterialesScreen> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounceTimer;
  int? _categoriaSeleccionadaId;
  _FiltroEstadoStock _filtroEstado = _FiltroEstadoStock.todos;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _debounceTimer?.cancel();
    super.dispose();
  }

  // Debounce de ~400ms para búsqueda (HU-412)
  void _onSearchChanged() {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 400), () {
      final area = ref.read(areaSeleccionadaProvider);
      ref.read(filtroMaterialesProvider.notifier).state = FiltroMateriales(
        query: _searchController.text.trim().isEmpty ? null : _searchController.text.trim(),
        areaId: area?.id,
        categoriaId: _categoriaSeleccionadaId,
      );
    });
  }

  void _onCategoriaSelected(int? catId) {
    setState(() => _categoriaSeleccionadaId = catId);
    final area = ref.read(areaSeleccionadaProvider);
    ref.read(filtroMaterialesProvider.notifier).state = FiltroMateriales(
      query: _searchController.text.trim().isEmpty ? null : _searchController.text.trim(),
      areaId: area?.id,
      categoriaId: catId,
    );
  }

  void _mostrarGuiaRapida(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Guía rápida de Inventario',
                    style: CeosTheme.heading(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  IconButton(
                    icon: const Icon(PhosphorIconsRegular.x),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const _ItemGuiaRapida(
                color: CeosColors.statusSuccess,
                titulo: 'Colores de estado',
                descripcion: 'Verde = stock normal • Amarillo = stock bajo • Rojo = sin stock.',
              ),
              const SizedBox(height: 10),
              const _ItemGuiaRapida(
                color: CeosColors.areaOdontologia,
                titulo: 'Entrada, Salida y Ajuste',
                descripcion: 'Entrada suma lotes nuevos • Salida descuenta lo que vence antes • Ajuste corrige conteos físicos.',
              ),
              const SizedBox(height: 10),
              const _ItemGuiaRapida(
                color: CeosColors.statusWarning,
                titulo: 'Escáner con cámara (opcional)',
                descripcion: 'Escanea cajas con código de barras para buscarlas al instante o crear materiales nuevos sin escribir.',
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _escanearParaBuscar(bool puedeRegistrarEntrada) async {
    final codigo = await EscanerCodigoBarrasModal.abrir(context);
    if (codigo == null || codigo.isEmpty || !mounted) return;

    try {
      final repo = ref.read(inventarioRepositoryProvider);
      final mat = await repo.buscarMaterialPorCodigoBarras(codigo);
      if (!mounted) return;

      if (mat != null) {
        await context.push('/inventario/material/${mat.id}');
        if (mounted) {
          ref.invalidate(materialesFiltradosProvider);
        }
        return;
      }

      _searchController.text = codigo;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No hay ningún material registrado con el código "$codigo".'),
          backgroundColor: CeosColors.statusWarning,
          action: puedeRegistrarEntrada
              ? SnackBarAction(
                  label: 'Registrar',
                  textColor: Colors.white,
                  onPressed: () => context.push('/inventario/registrar-entrada'),
                )
              : null,
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppException.friendlyMessage(e)),
            backgroundColor: CeosColors.statusDanger,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final areaSeleccionada = ref.watch(areaSeleccionadaProvider);
    final categoriasAsync = ref.watch(categoriasProvider(areaSeleccionada?.id));
    final materialesAsync = ref.watch(materialesFiltradosProvider);
    final permisosAsync = ref.watch(permisosEfectivosProvider);
    final esSuperadmin = ref.watch(esSuperadminProvider);

    final puedeRegistrarEntrada = esSuperadmin ||
        permisosAsync.maybeWhen(
          data: (p) => p.contains('registrar_entrada') || p.contains('gestionar_inventario'),
          orElse: () => false,
        );

    final puedeGestionarCatalogo = esSuperadmin ||
        permisosAsync.maybeWhen(
          data: (p) => p.contains('gestionar_catalogo_inventario'),
          orElse: () => false,
        );

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(PhosphorIconsRegular.arrowLeft),
          tooltip: 'Inicio',
          onPressed: () => context.canPop() ? context.pop() : context.go('/home'),
        ),
        title: const Text('Inventario de Materiales'),
        actions: [
          IconButton(
            icon: const Icon(PhosphorIconsRegular.question, size: 22),
            tooltip: 'Guía rápida',
            onPressed: () => _mostrarGuiaRapida(context),
          ),
          if (puedeGestionarCatalogo)
            IconButton(
              icon: const Icon(PhosphorIconsRegular.slidersHorizontal, size: 22),
              tooltip: 'Gestión de Catálogo',
              onPressed: () => context.push('/inventario/gestion'),
            ),
          if (puedeRegistrarEntrada)
            IconButton(
              icon: const Icon(PhosphorIconsRegular.plusCircle, size: 24),
              tooltip: 'Registrar Entrada',
              onPressed: () => context.push('/inventario/registrar-entrada'),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Selector de Área
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: SelectorArea(
                showHeader: false,
                onAreaSelected: (area) {
                  setState(() => _categoriaSeleccionadaId = null);
                },
              ),
            ),

            // Search Bar con Debounce + Escáner (HU-412)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        hintText: 'Buscar material por nombre o código...',
                        prefixIcon: const Icon(PhosphorIconsRegular.magnifyingGlass, size: 20),
                        suffixIcon: _searchController.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(PhosphorIconsRegular.x, size: 18),
                                onPressed: () {
                                  _searchController.clear();
                                  _onSearchChanged();
                                },
                              )
                            : null,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.outlined(
                    onPressed: () => _escanearParaBuscar(puedeRegistrarEntrada),
                    icon: const Icon(PhosphorIconsRegular.barcode, size: 22),
                    tooltip: 'Escanear código de barras',
                    style: IconButton.styleFrom(
                      foregroundColor: CeosColors.areaOdontologia,
                      side: BorderSide(color: CeosColors.areaOdontologia.withValues(alpha: 0.5)),
                      padding: const EdgeInsets.all(12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ],
              ),
            ),

            // Chips de Categorías (HU-412 / T-AJUSTE-MV.45)
            // Solo se muestran las categorías cuando hay un área seleccionada
            if (areaSeleccionada != null)
              categoriasAsync.maybeWhen(
                data: (categorias) => categorias.isNotEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                        child: ChipsCategoria(
                          categorias: categorias,
                          categoriaSeleccionadaId: _categoriaSeleccionadaId,
                          onCategoriaSelected: _onCategoriaSelected,
                        ),
                      )
                    : const SizedBox.shrink(),
                orElse: () => const SizedBox.shrink(),
              ),

            // Chips rápidos de estado de stock
            materialesAsync.maybeWhen(
              data: (todos) {
                final bajos = todos.where((m) => m.stockTotal > 0 && m.stockTotal <= m.stockMinimo).length;
                final sinStock = todos.where((m) => m.stockTotal == 0).length;
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: Text('Todos (${todos.length})'),
                        selected: _filtroEstado == _FiltroEstadoStock.todos,
                        onSelected: (_) => setState(() => _filtroEstado = _FiltroEstadoStock.todos),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: Text('Stock bajo ($bajos)'),
                        selected: _filtroEstado == _FiltroEstadoStock.bajo,
                        selectedColor: CeosColors.statusWarning.withValues(alpha: 0.2),
                        onSelected: (_) => setState(() => _filtroEstado = _FiltroEstadoStock.bajo),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: Text('Sin stock ($sinStock)'),
                        selected: _filtroEstado == _FiltroEstadoStock.sinStock,
                        selectedColor: CeosColors.statusDanger.withValues(alpha: 0.2),
                        onSelected: (_) => setState(() => _filtroEstado = _FiltroEstadoStock.sinStock),
                      ),
                    ],
                  ),
                );
              },
              orElse: () => const SizedBox.shrink(),
            ),

            const SizedBox(height: 4),

            // Lista de Materiales con pull-to-refresh
            Expanded(
              child: materialesAsync.when(
                data: (todosMateriales) {
                  final materiales = switch (_filtroEstado) {
                    _FiltroEstadoStock.todos => todosMateriales,
                    _FiltroEstadoStock.bajo =>
                      todosMateriales.where((m) => m.stockTotal > 0 && m.stockTotal <= m.stockMinimo).toList(),
                    _FiltroEstadoStock.sinStock =>
                      todosMateriales.where((m) => m.stockTotal == 0).toList(),
                  };
                  if (materiales.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              PhosphorIconsRegular.package,
                              size: 48,
                              color: CeosColors.lightTextMuted,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'No hay materiales aquí todavía.',
                              style: CeosTheme.heading(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Prueba limpiando los filtros o registra tu primera entrada para crear un material.',
                              style: CeosTheme.body(color: CeosColors.lightTextSecondary),
                              textAlign: TextAlign.center,
                            ),
                            if (puedeRegistrarEntrada) ...[
                              const SizedBox(height: 16),
                              ElevatedButton.icon(
                                onPressed: () => context.push('/inventario/registrar-entrada'),
                                icon: const Icon(PhosphorIconsRegular.plus),
                                label: const Text('Registrar primera entrada'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  }

                  return RefreshIndicator(
                    onRefresh: () async {
                      ref.invalidate(materialesFiltradosProvider);
                    },
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
                      itemCount: materiales.length,
                      itemBuilder: (context, index) {
                        final mat = materiales[index];
                        return CardMaterial(
                          material: mat,
                          onTap: () {
                            context.push('/inventario/material/${mat.id}');
                          },
                          onEdit: puedeGestionarCatalogo
                              ? () async {
                                  await context.push(
                                    '/inventario/materiales/${mat.id}/editar',
                                    extra: mat,
                                  );
                                  if (context.mounted) {
                                    ref.invalidate(materialesFiltradosProvider);
                                    ref.invalidate(materialesAdminProvider);
                                  }
                                }
                              : null,
                        );
                      },
                    ),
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
                          onPressed: () => ref.invalidate(materialesFiltradosProvider),
                          child: const Text('Reintentar'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: (puedeRegistrarEntrada || puedeGestionarCatalogo)
          ? FloatingActionButton.extended(
              heroTag: 'fab_registrar_entrada',
              backgroundColor: CeosColors.areaOdontologia,
              foregroundColor: Colors.white,
              icon: Icon(
                puedeRegistrarEntrada ? PhosphorIconsRegular.plus : PhosphorIconsRegular.cube,
                size: 20,
              ),
              label: Text(
                puedeRegistrarEntrada ? 'Registrar Entrada' : 'Nuevo Material',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              onPressed: () async {
                if (puedeRegistrarEntrada) {
                  await context.push('/inventario/registrar-entrada');
                  if (context.mounted) {
                    ref.invalidate(materialesFiltradosProvider);
                    ref.invalidate(materialesAdminProvider);
                  }
                } else {
                  final area = ref.read(areaSeleccionadaProvider);
                  final nuevo = await context.push<MaterialModel>(
                    '/inventario/materiales/crear?areaId=${area?.id ?? ''}',
                  );
                  if (nuevo != null && context.mounted) {
                    ref.invalidate(materialesFiltradosProvider);
                  }
                }
              },
            )
          : null,
    );
  }
}

class _ItemGuiaRapida extends StatelessWidget {
  final Color color;
  final String titulo;
  final String descripcion;

  const _ItemGuiaRapida({
    required this.color,
    required this.titulo,
    required this.descripcion,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          margin: const EdgeInsets.only(top: 5),
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                titulo,
                style: CeosTheme.heading(fontSize: 13.5, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 2),
              Text(
                descripcion,
                style: CeosTheme.body(fontSize: 12.5, color: context.textSecondary),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
