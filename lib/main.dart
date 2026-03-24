import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

void main() async {
  // 1. Asegura que Flutter esté listo antes de llamar a la nube
  WidgetsFlutterBinding.ensureInitialized();

  try {
    // 2. Inicializa Firebase (Nube de Google)
    await Firebase.initializeApp();
  } catch (e) {
    debugPrint("Error de conexión a la nube: $e");
  }

  runApp(const AgendaApp());
}

enum Role { admin, editor, viewer }

class User {
  String username, password;
  Role role;
  User({required this.username, required this.password, required this.role});
}

class AgendaApp extends StatelessWidget {
  const AgendaApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AgendaFBM',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        colorSchemeSeed: Colors.blue,
        scaffoldBackgroundColor: Colors.white,
      ),
      home: const AuthPage(),
    );
  }
}

class AuthPage extends StatefulWidget {
  const AuthPage({super.key});
  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final _formKey = GlobalKey<FormState>();
  String userStr = '', passStr = '';

  void _login() async {
    _formKey.currentState!.save();

    // Acceso de emergencia Admin inicial
    if (userStr == 'admin' && passStr == '123') {
      _goToHome(User(username: 'admin', password: '123', role: Role.admin));
      return;
    }

    try {
      // Buscar usuario en Firestore (Nube)
      var userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(userStr)
          .get();
      if (userDoc.exists && userDoc.data()?['pass'] == passStr) {
        _goToHome(User(
            username: userStr,
            password: passStr,
            role: Role.values[userDoc.data()?['role']]));
      } else {
        _showSnack('Usuario o clave incorrectos');
      }
    } catch (e) {
      _showSnack('Error de red: Verifique su conexión');
    }
  }

  void _goToHome(User user) {
    Navigator.pushReplacement(context,
        MaterialPageRoute(builder: (_) => HomePage(currentUser: user)));
  }

  void _showSnack(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
          child: Padding(
              padding: const EdgeInsets.all(30),
              child: Form(
                  key: _formKey,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text('AgendaFBM',
                        style: TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.bold,
                            color: Colors.blue)),
                    const SizedBox(height: 20),
                    TextFormField(
                        decoration: const InputDecoration(labelText: 'Usuario'),
                        onSaved: (v) => userStr = v!),
                    TextFormField(
                        decoration:
                            const InputDecoration(labelText: 'Contraseña'),
                        obscureText: true,
                        onSaved: (v) => passStr = v!),
                    const SizedBox(height: 30),
                    ElevatedButton(
                        onPressed: _login, child: const Text('Entrar')),
                  ])))),
    );
  }
}

class HomePage extends StatefulWidget {
  final User currentUser;
  const HomePage({super.key, required this.currentUser});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  String _formatDate(DateTime date) {
    final meses = [
      'enero',
      'febrero',
      'marzo',
      'abril',
      'mayo',
      'junio',
      'julio',
      'agosto',
      'septiembre',
      'octubre',
      'noviembre',
      'diciembre'
    ];
    return "${date.day} de ${meses[date.month - 1]} de ${date.year}";
  }

  void _showEventDialog() {
    String title = '';
    DateTime date = DateTime.now();
    showDialog(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, setD) => AlertDialog(
                  title: const Text('Nueva Entrada'),
                  content: Column(mainAxisSize: MainAxisSize.min, children: [
                    TextField(
                        decoration: const InputDecoration(labelText: 'Asunto'),
                        onChanged: (v) => title = v),
                    ListTile(
                        title: Text(_formatDate(date)),
                        trailing: const Icon(Icons.event),
                        onTap: () async {
                          DateTime? d = await showDatePicker(
                              context: ctx,
                              initialDate: date,
                              firstDate: DateTime(2024),
                              lastDate: DateTime(2030));
                          if (d != null) setD(() => date = d);
                        })
                  ]),
                  actions: [
                    ElevatedButton(
                        onPressed: () {
                          if (title.isEmpty) return;
                          _db.collection('events').add({
                            'title': title,
                            'date': date.toIso8601String(),
                            'by': widget.currentUser.username,
                            'role': widget.currentUser.role.index
                          });
                          Navigator.pop(ctx);
                        },
                        child: const Text('Guardar'))
                  ],
                )));
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = widget.currentUser.role == Role.admin;
    return Scaffold(
      appBar:
          AppBar(title: const Text('AgendaFBM'), centerTitle: true, actions: [
        IconButton(
            icon: const Icon(Icons.logout, color: Colors.red),
            onPressed: () => Navigator.pushReplacement(
                context, MaterialPageRoute(builder: (_) => const AuthPage())))
      ]),
      body: StreamBuilder<QuerySnapshot>(
        stream: _db.collection('events').orderBy('date').snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('Error de conexión'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          var docs = snapshot.data!.docs;
          return ListView.builder(
            itemCount: docs.length,
            itemBuilder: (context, i) {
              var data = docs[i].data() as Map<String, dynamic>;
              return Card(
                  child: ListTile(
                title: Text(data['title'],
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(
                    "${_formatDate(DateTime.parse(data['date']))}\\nPor: ${data['by']}"),
                trailing: isAdmin
                    ? IconButton(
                        icon: const Icon(Icons.delete, color: Colors.red),
                        onPressed: () => docs[i].reference.delete())
                    : null,
              ));
            },
          );
        },
      ),
      floatingActionButton: widget.currentUser.role != Role.viewer
          ? FloatingActionButton(
              onPressed: _showEventDialog, child: const Icon(Icons.add))
          : null,
    );
  }
}