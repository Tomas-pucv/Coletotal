import 'package:material_ui/material_ui.dart';

import 'package:taxi1/models/recorrido.dart';
import 'package:taxi1/services/puntos_de_sena.dart';
import 'package:taxi1/theme/line_colors.dart';

/// El nombre corto de una línea ("10 T") sobre su color: la misma insignia que
/// lleva en el mapa, para las listas y tarjetas. Así se reconoce de un lado al
/// otro por el texto y no sólo por el color.
class InsigniaLinea extends StatelessWidget {
  const InsigniaLinea(this.linea, {super.key, this.grande = false});

  final Recorrido linea;
  final bool grande;

  @override
  Widget build(BuildContext context) {
    final colores = LineColors.of(context, linea);
    final estilo = Theme.of(context).textTheme;
    // El nombre completo va siempre al lado: leer los dos sería repetir.
    return ExcludeSemantics(
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.4,
        child: Container(
          constraints: BoxConstraints(minWidth: grande ? 52 : 40),
          padding: EdgeInsets.symmetric(
            horizontal: grande ? 12 : 8,
            vertical: grande ? 6 : 4,
          ),
          decoration: ShapeDecoration(
            color: colores.color,
            shape: const StadiumBorder(),
          ),
          child: Text(
            PuntosDeSena.etiqueta(linea),
            style: (grande ? estilo.titleMedium : estilo.labelLarge)?.copyWith(
              color: colores.texto,
              fontWeight: FontWeight.w800,
            ),
            textAlign: TextAlign.center,
            maxLines: 1,
            softWrap: false,
          ),
        ),
      ),
    );
  }
}
