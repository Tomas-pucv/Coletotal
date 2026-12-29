
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:latlong2/latlong.dart';

import 'package:taxi1/l10n/app_localizations.dart';
import 'package:taxi1/models/colectivo_activo.dart';
import 'package:taxi1/models/recorrido.dart';
import 'package:taxi1/services/line_planner.dart';
import 'package:taxi1/services/puntos_de_sena.dart';
import 'package:taxi1/services/recorridos_service.dart';
import 'package:taxi1/services/route_service.dart';
import 'package:taxi1/theme/app_colors.dart';
import 'package:taxi1/theme/app_spacing.dart';
import 'package:taxi1/utils/distance_format.dart';
import 'package:taxi1/utils/patente.dart';
import 'package:taxi1/widgets/line_suggestions_sheet.dart';
import 'package:taxi1/widgets/map_overlay_card.dart';
import 'package:taxi1/widgets/metric_chip.dart';

/// Ficha de detalle de un colectivo seleccionado en el mapa.
class ColectivoSheet extends StatelessWidget {
  const ColectivoSheet({
    super.key,
    required this.colectivo,
    required this.ahora,
  });

  final ColectivoActivo colectivo;

  /// Hora del servidor al abrir la ficha.
  final DateTime ahora;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final status = AppStatusColors.of(context);
    final offline = colectivo.seemsOffline(ahora);
    final id = colectivo.recorridoId;
    final linea = id == null ? null : RecorridosService.instance.byId(id);
    final estadoColor = linea != null
        ? Color(linea.colorValue).withValues(alpha: 1)
        : status.disponible;
    final antiguedad = colectivo.antiguedad(ahora);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.sm,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: estadoColor.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.directions_car,
                    color: estadoColor,
                    size: 28,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.colectivoTitle(
                          formatPatente(colectivo.idVehiculo),
                        ),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        colectivo.recorridoNombre ?? l10n.colectivoNoRoute,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                MetricChip(
                  icon: Icons.circle,
                  label: l10n.turnoOn,
                  color: status.disponible,
                ),
                if (offline)
                  MetricChip(
                    icon: Icons.signal_cellular_off,
                    label: l10n.colectivoNoSignal,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
              ],
            ),
            if (antiguedad != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                l10n.colectivoLastSignal(formatAgo(antiguedad, l10n)),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
          ],
        ),
      ),
    );
  }
}

/// Hacia dónde va un punto de seña: "Hacia Alto el Yugo", "Hacia el centro"
/// o, sin cartola, "Ida" / "Vuelta".
String destinoTexto(PuntoDeSena sena, AppLocalizations l10n) {
  final destino = sena.destino;
  if (destino == null) return sentidoLabel(sena.sentido, l10n);
  if (destino.esCentro) return l10n.hailTowardCenter;
  return l10n.hailToward(destino.lugar!);
}

/// Los puntos de seña a marcar, con un booleano que dice si ese punto sirve
/// para los dos sentidos:
/// - a menos de 30 m uno del otro (la misma calle), uno solo, "ida y regreso";
/// - a menos de 150 m (veredas opuestas de una avenida), sólo el del
///   [sentido] elegido: los dos íconos se taparían, y el otro sentido sigue a
///   un toque en la tarjeta;
/// - más lejos, los dos.
List<(PuntoDeSena, bool)> senasAMostrar(
  List<PuntoDeSena> senas,
  Sentido? sentido,
) {
  if (senas.length == 2) {
    final metros = const Distance().as(
      LengthUnit.Meter,
      senas[0].punto,
      senas[1].punto,
    );
    if (metros < 30) {
      final cercana = senas[0].metros <= senas[1].metros ? senas[0] : senas[1];
      return [(cercana, true)];
    }
    if (metros < 150) {
      return [
        for (final s in senas)
          if (s.sentido == sentido) (s, false),
      ];
    }
  }
  return [for (final s in senas) (s, false)];
}

/// La línea elegida (sin viaje): dónde hacerle seña, cuánto caminar hasta ahí
/// y, si el otro sentido pasa por otra calle, el botón para tomarlo en ese.
class SenaCard extends StatelessWidget {
  const SenaCard({
    super.key,
    required this.linea,
    required this.senas,
    required this.sentido,
    this.colectivoSeleccionado,
    required this.metrosDesdeTi,
    required this.routeInfo,
    required this.onClose,
    required this.onSwitch,
    required this.onTap,
  });

  final Recorrido linea;
  final List<PuntoDeSena> senas;
  final Sentido? sentido;
  final ColectivoActivo? colectivoSeleccionado;

  /// A cuánto queda del pasajero el punto de seña elegido (`null` sin GPS).
  final double? metrosDesdeTi;
  final RouteResult? routeInfo;
  final VoidCallback onClose;
  final ValueChanged<Sentido> onSwitch;

  /// Al tocar la tarjeta, el mapa se centra en el punto de seña.
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final color = Color(linea.colorValue).withValues(alpha: 1);
    final elegida = senas.where((s) => s.sentido == sentido).firstOrNull;
    final mostrar = senasAMostrar(senas, sentido);
    final ambos = mostrar.length == 1 && mostrar.first.$2;
    final otra = ambos
        ? null
        : senas.where((s) => s.sentido != sentido).firstOrNull;

    return MapOverlayCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: color,
                child: Text(
                  linea.sigla,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: AppStatusColors.onColorFor(color),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      linea.nombre,
                      style: theme.textTheme.titleSmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (elegida != null)
                      Text(
                        '${l10n.hailHere} · '
                        '${ambos ? l10n.hailBothWays : destinoTexto(elegida, l10n)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                tooltip: l10n.clearLine,
                onPressed: onClose,
              ),
            ],
          ),
          if (elegida != null) ...[
            const SizedBox(height: AppSpacing.sm),
            // Wrap y no Row: con la fuente grande pasan a otra línea.
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (colectivoSeleccionado case final col?)
                  MetricChip(
                    icon: Icons.directions_car,
                    label: l10n.colectivoTitle(formatPatente(col.idVehiculo)),
                    color: color,
                  ),
                // Cerca, lo que se camina; lejos (o sin GPS), a cuánto pasa.
                if (routeInfo case final info?)
                  MetricChip(
                    icon: Icons.straighten,
                    label: formatDistance(info.distanceMeters, l10n),
                    color: scheme.primary,
                  )
                else if (metrosDesdeTi case final metros?)
                  MetricChip(
                    icon: Icons.straighten,
                    label: l10n.linesPassesAt(
                      formatDistanciaCorta(metros, l10n),
                    ),
                    color: scheme.primary,
                  ),
                if (routeInfo case final info?)
                  MetricChip(
                    icon: Icons.directions_walk,
                    label: formatDurationSeconds(info.durationSeconds, l10n),
                    color: scheme.tertiary,
                  ),
                if (otra != null)
                  ActionChip(
                    avatar: const Icon(Icons.swap_horiz, size: 18),
                    label: Text(destinoTexto(otra, l10n)),
                    tooltip: l10n.hailSwitch,
                    visualDensity: VisualDensity.compact,
                    onPressed: () => onSwitch(otra.sentido),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Tarjeta del viaje armado: qué línea tomar y en qué sentido, cuánto caminar
/// hasta ella y cuánto desde la bajada.
class TripCard extends StatelessWidget {
  const TripCard({
    super.key,
    required this.viaje,
    required this.routeInfo,
    required this.onClose,
    required this.onTap,
  });

  final LineSuggestion viaje;
  final RouteResult? routeInfo;
  final VoidCallback onClose;

  /// Al tocar la tarjeta, el mapa se centra en el punto de subida.
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final linea = viaje.recorrido;

    return MapOverlayCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 14,
                backgroundColor: Color(linea.colorValue),
                child: const Icon(
                  Icons.directions_car,
                  size: 16,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${linea.nombre} · ${sentidoLabel(viaje.sentido, l10n)}',
                      style: theme.textTheme.titleSmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      l10n.tripBoardHint,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: onClose,
                tooltip: l10n.closeRoute,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          // Wrap y no Row: con la fuente al 140% las métricas pasan a una
          // segunda línea en vez de desbordar.
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // Mientras se calcula la ruta a pie, la distancia en línea
              // recta hasta la línea.
              MetricChip(
                icon: Icons.straighten,
                label: formatDistance(
                  routeInfo?.distanceMeters ?? viaje.metrosHastaLinea,
                  l10n,
                ),
                color: scheme.primary,
              ),
              if (routeInfo case final info?)
                MetricChip(
                  icon: Icons.directions_walk,
                  label: formatDurationSeconds(info.durationSeconds, l10n),
                  color: scheme.tertiary,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            l10n.suggestWalkFromLine(
              formatDistance(viaje.metrosDesdeLinea, l10n),
            ),
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            l10n.tapToSeeBoarding,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.primary,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ),
    );
  }
}
