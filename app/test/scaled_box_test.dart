import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zapisnik/blocks/scaled_box.dart';

void main() {
  testWidgets('tlačítko ve zvětšené části jde stisknout', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              child: ScaledBox(
                scale: 1.4,
                child: SizedBox(
                  width: 200,
                  height: 200,
                  child: Align(
                    alignment: Alignment.bottomRight,
                    child: TextButton(
                      onPressed: () => taps++,
                      child: const Text('Řádek'),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    expect(tester.getSize(find.byType(ScaledBox)), const Size(280, 280));
    await tester.tap(find.text('Řádek'));
    expect(taps, 1);
  });
}
