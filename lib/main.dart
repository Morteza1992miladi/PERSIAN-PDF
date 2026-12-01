import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pdfrx/pdfrx.dart';

import 'editor.dart';

const kTeal = Color(0xFF1F4E5F);
const kPaper = Color(0xFFF6F1E7);

void main() => runApp(const App());

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PERSIAN PDF EDITOR',
      debugShowCheckedModeBanner: false,
      locale: const Locale('fa'),
      supportedLocales: const [Locale('fa'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: kTeal,
        scaffoldBackgroundColor: kPaper,
        textTheme: GoogleFonts.vazirmatnTextTheme(),
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  Future<void> _open(BuildContext context) async {
    final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['pdf']);
    final path = res?.files.single.path;
    if (path == null || !context.mounted) return;
    Navigator.push(context, MaterialPageRoute(builder: (_) => ReaderPage(path: path)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.menu_book_rounded, size: 88, color: kTeal),
          const SizedBox(height: 16),
          Text('PERSIAN PDF EDITOR', textAlign: TextAlign.center, style: GoogleFonts.lalezar(fontSize: 34, color: kTeal)),
          const Text('فارسی · العربية · English'),
          const SizedBox(height: 32),
          FilledButton.icon(
            onPressed: () => _open(context),
            icon: const Icon(Icons.folder_open),
            label: const Padding(padding: EdgeInsets.all(12), child: Text('باز کردن PDF', style: TextStyle(fontSize: 18))),
          ),
        ]),
      ),
    );
  }
}

class ReaderPage extends StatefulWidget {
  final String path;
  const ReaderPage({super.key, required this.path});

  @override
  State<ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends State<ReaderPage> {
  final ctrl = PdfViewerController();

  @override
  Widget build(BuildContext context) {
    final name = widget.path.split('/').last;
    return Scaffold(
      appBar: AppBar(title: Text(name, overflow: TextOverflow.ellipsis)),
      body: PdfViewer.file(widget.path, controller: ctrl),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: kTeal,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.edit),
        label: const Text('ویرایش', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
        onPressed: () {
          final page = (ctrl.pageNumber ?? 1) - 1;
          Navigator.push(context, MaterialPageRoute(builder: (_) => EditorPage(path: widget.path, initialPage: page)));
        },
      ),
    );
  }
}
