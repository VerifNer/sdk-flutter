// The example app grows with the SDK: for now it only hosts the native
// side's on-device tests (integration_test/). Plain widgets, no Material:
// the SDK's screens do not depend on it either.
import 'package:flutter/widgets.dart';

void main() => runApp(const Directionality(
      textDirection: TextDirection.ltr,
      child: Center(child: Text('VerifNer Flutter SDK')),
    ));
