import 'package:battle_team/l10n/l10n.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// {@template place_form}
/// The coordinates of a place of the map, typed: how a player who cannot point
/// at the ground names it. [onPlace] gets them, in metres, once both are on a
/// map of [widthM] by [depthM] metres; else the first wrong field says what it
/// takes, and has the focus.
/// {@endtemplate}
class PlaceForm extends StatefulWidget {
  /// {@macro place_form}
  const new({
    required this.widthM,
    required this.depthM,
    required this.onPlace,
    super.key,
  });

  /// The map's width, west to east, in metres.
  final double widthM;

  /// The map's depth, north to south, in metres.
  final double depthM;

  /// Called with the metres east and south of the map's north-west corner.
  final void Function(double x, double y) onPlace;

  @override
  State<PlaceForm> createState() => _PlaceFormState();
}

class _PlaceFormState extends State<PlaceForm> {
  final _form = GlobalKey<FormState>();
  final _x = TextEditingController();
  final _y = TextEditingController();
  final _xFocus = FocusNode();
  final _yFocus = FocusNode();

  @override
  void dispose() {
    _x.dispose();
    _y.dispose();
    _xFocus.dispose();
    _yFocus.dispose();
    super.dispose();
  }

  /// The last whole metre on a map [lengthM] long: its far edge is off it.
  static int _last(double lengthM) => lengthM.ceil() - 1;

  static bool _isOn(double lengthM, String text) =>
      switch (int.tryParse(text)) {
        final metres? => metres <= _last(lengthM),
        null => false,
      };

  void _submit() {
    if (_form.currentState!.validate()) {
      widget.onPlace(double.parse(_x.text), double.parse(_y.text));
      return;
    }
    (_isOn(widget.widthM, _x.text) ? _yFocus : _xFocus).requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    Widget metres({
      required String label,
      required String name,
      required double lengthM,
      required TextEditingController controller,
      required FocusNode focus,
      required TextInputAction action,
      ValueChanged<String>? onSubmitted,
    }) => TextFormField(
      controller: controller,
      focusNode: focus,
      decoration: InputDecoration(
        labelText: label,
        errorMaxLines: 4,
        border: const OutlineInputBorder(),
      ),
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      textInputAction: action,
      onFieldSubmitted: onSubmitted,
      validator: (text) => _isOn(lengthM, text ?? '')
          ? null
          : l10n.surroundingsOutside(name, _last(lengthM)),
    );
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          metres(
            label: l10n.surroundingsX,
            name: 'x',
            lengthM: widget.widthM,
            controller: _x,
            focus: _xFocus,
            action: TextInputAction.next,
          ),
          const SizedBox(height: 12),
          metres(
            label: l10n.surroundingsY,
            name: 'y',
            lengthM: widget.depthM,
            controller: _y,
            focus: _yFocus,
            action: TextInputAction.done,
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 8),
          FilledButton.tonal(
            onPressed: _submit,
            child: Text(l10n.placeMenuLabel),
          ),
        ],
      ),
    );
  }
}
