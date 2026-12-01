import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

class AppFont {
  final String key;
  final String name;
  final String category;
  final TextStyle Function(double size) style;
  final Future<pw.Font> Function() pdf;
  AppFont(this.key, this.name, this.category, this.style, this.pdf);
}

final List<AppFont> appFonts = [
  AppFont('nastaliq', 'نستعلیق', 'خوشنویسی', (s) => GoogleFonts.notoNastaliqUrdu(fontSize: s), PdfGoogleFonts.notoNastaliqUrduRegular),
  AppFont('ruqaa', 'رقعه', 'خوشنویسی', (s) => GoogleFonts.arefRuqaa(fontSize: s), PdfGoogleFonts.arefRuqaaRegular),
  AppFont('amiri', 'نسخ امیری', 'قدیمی', (s) => GoogleFonts.amiri(fontSize: s), PdfGoogleFonts.amiriRegular),
  AppFont('kufi', 'کوفی', 'قدیمی', (s) => GoogleFonts.reemKufi(fontSize: s), PdfGoogleFonts.reemKufiRegular),
  AppFont('vazir', 'وزیرمتن', 'مدرن', (s) => GoogleFonts.vazirmatn(fontSize: s), PdfGoogleFonts.vazirmatnRegular),
  AppFont('lalezar', 'لاله‌زار', 'تیتر', (s) => GoogleFonts.lalezar(fontSize: s), PdfGoogleFonts.lalezarRegular),
  AppFont('playfair', 'Playfair', 'English', (s) => GoogleFonts.playfairDisplay(fontSize: s), PdfGoogleFonts.playfairDisplayRegular),
  AppFont('vibes', 'Great Vibes', 'Script', (s) => GoogleFonts.greatVibes(fontSize: s), PdfGoogleFonts.greatVibesRegular),
];

AppFont fontByKey(String key) => appFonts.firstWhere((f) => f.key == key, orElse: () => appFonts.first);

final _arabicScript = RegExp(r'[؀-ۿݐ-ݿﭐ-﷿ﹰ-﻿]');
final _harakat = RegExp(r'[ً-ْ]');
final _persianOnly = RegExp(r'[پچژگ]');

bool isRtl(String t) => _arabicScript.hasMatch(t);

String guessFont(String t) {
  if (_harakat.hasMatch(t)) return 'amiri';
  if (_persianOnly.hasMatch(t)) return 'nastaliq';
  if (_arabicScript.hasMatch(t)) return 'amiri';
  return 'playfair';
}
