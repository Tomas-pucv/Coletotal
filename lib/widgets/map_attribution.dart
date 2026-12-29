import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:taxi1/config/map_config.dart';
import 'package:taxi1/theme/app_spacing.dart';

/// [MapCredit] en una esquina del mapa, para los mapas sin nada encima ahí.
class MapAttribution extends StatelessWidget {
  const MapAttribution({
    super.key,
    this.style = MapStyle.normal,
    this.alignment = Alignment.bottomLeft,
  });

  final MapStyle style;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Align(
      alignment: alignment,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xs),
        child: MapCredit(style: style),
      ),
    ),
  );
}

/// Crédito de los datos del mapa.
///
/// Lo exige la licencia de OpenStreetMap (ODbL) para todo mapa hecho con sus
/// datos, y Esri para su foto aérea. Va siempre a la vista, como recomienda la
/// fundación OSM: las pantallas con una tarjeta abajo lo ponen sobre ella (ver
/// `AppMap.attributionAlignment`). Reemplaza al botón "i" de MapLibre, que
/// esconde el crédito detrás de un toque. Al tocarlo abre la página de
/// derechos de OSM.
class MapCredit extends StatelessWidget {
  const MapCredit({super.key, this.style = MapStyle.normal});

  final MapStyle style;

  static final Uri _osmCopyright = Uri.parse(
    'https://www.openstreetmap.org/copyright',
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface.withValues(alpha: 0.8),
      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () =>
            launchUrl(_osmCopyright, mode: LaunchMode.externalApplication),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs / 2,
          ),
          child: Text(
            style == MapStyle.satellite
                ? '© OpenStreetMap · Esri'
                : '© OpenStreetMap',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}
