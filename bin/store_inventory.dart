import 'dart:io';

import 'package:store_inventory/store_inventory.dart';

/// Точка входу консольного застосунку лабораторної роботи 4.
///
/// Уся бізнес-логіка винесена в `lib/` та `lib/src/`; у `bin/` міститься
/// лише запуск CLI-обробника та встановлення коду завершення `exitCode`.
Future<void> main(List<String> arguments) async {
  exitCode = await runCli(arguments);
}
