import 'package:equatable/equatable.dart';

/// Input type rendered by the touch-first parameter editor.
enum DosParamType {
  integer,
  port,
  boolean,
  choice,
  ip,
  interface,
  mac,
  payload,
}

/// One option of a [DosParamType.choice] or [DosParamType.payload] parameter.
final class DosParamChoice extends Equatable {
  const DosParamChoice({required this.value, required this.label});

  final String value;
  final String label;

  @override
  List<Object?> get props => [value, label];
}

/// Declarative description of a technique parameter.
///
/// The catalog defines these specs; the UI and SDUI render inputs from them and
/// the builders validate the resolved [DosRunConfig] values.
final class DosParamSpec extends Equatable {
  const DosParamSpec({
    required this.name,
    required this.label,
    required this.type,
    this.required = false,
    this.defaultValue,
    this.min,
    this.max,
    this.step,
    this.choices = const [],
    this.help = '',
    this.advanced = false,
  });

  final String name;
  final String label;
  final DosParamType type;
  final bool required;
  final Object? defaultValue;
  final int? min;
  final int? max;
  final int? step;
  final List<DosParamChoice> choices;
  final String help;
  final bool advanced;

  bool get isNumeric =>
      type == DosParamType.integer || type == DosParamType.port;

  bool get hasChoices => choices.isNotEmpty;

  DosParamChoice? choiceFor(Object? value) {
    final text = value?.toString();
    if (text == null) return null;
    for (final choice in choices) {
      if (choice.value == text) return choice;
    }
    return null;
  }

  @override
  List<Object?> get props => [
    name,
    label,
    type,
    required,
    defaultValue,
    min,
    max,
    step,
    _choicesKey(choices),
    help,
    advanced,
  ];
}

String _choicesKey(List<DosParamChoice> choices) {
  return choices.map((choice) => '${choice.value}=${choice.label}').join('|');
}
