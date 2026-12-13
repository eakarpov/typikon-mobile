import 'package:flutter/material.dart';
import '../components/psalter_book_prayers.dart';
import '../components/pinch_zoom.dart';
import '../utils/reading_style.dart';

class PsalterBookPrayersPage extends StatelessWidget {
  final bool before;
  const PsalterBookPrayersPage({super.key, required this.before});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(before ? psalterBeforeTitle : psalterAfterTitle),
    ),
    body: PinchZoom(
      child: Container(
        color: readingBackgroundColor(context),
        child: ReadingColumn(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: PsalterBookPrayers(before: before),
          ),
        ),
      ),
    ),
  );
}
