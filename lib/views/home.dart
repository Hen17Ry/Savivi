import 'dart:async';
import 'package:flutter/material.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:easy_sms_receiver/easy_sms_receiver.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:savivi/service/momo_api.dart';
import 'package:savivi/db/db_helper.dart';

final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

class Home extends StatefulWidget {
  final Map<String, dynamic> user;

  const Home({super.key, required this.user});

  @override
  _HomeState createState() => _HomeState();
}

class _HomeState extends State<Home> {
  // SMS Receiver Instance
  final EasySmsReceiver easySmsReceiver = EasySmsReceiver.instance;

  @override
  void initState() {
    super.initState();
    _initializeNotifications();
    _loadTotalEpargne();
  }

  // State Variables
  String _easySmsReceiverStatus = "Undefined";
  String _message = "";
  bool isSwitched = false;
  bool isLoading = false;
  int _selectedIndex = 0;
  double _totalEpargne = 0.0;

  // Database Helper Instance
  final DbHelper dbHelper = DbHelper();

  /// Initialize Notifications
  void _initializeNotifications() {
    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/ic_launcher'); // Change to your app icon
    const InitializationSettings initializationSettings =
        InitializationSettings(android: initializationSettingsAndroid);

    flutterLocalNotificationsPlugin.initialize(initializationSettings);
  }

  /// Show Notification
  Future<void> showNotification(String amount) async {
    const AndroidNotificationDetails androidNotificationDetails =
        AndroidNotificationDetails(
      'epargne_channel', // ID du canal
      'Épargne Notifications', // Nom du canal
      channelDescription: 'Notifications pour l\'épargne',
      importance: Importance.high,
      priority: Priority.high,
    );

    const NotificationDetails notificationDetails =
        NotificationDetails(android: androidNotificationDetails);

    await flutterLocalNotificationsPlugin.show(
      0, // ID de la notification
      'Épargne réussie', // Titre
      'Vous venez d\'épargner $amount', // Corps
      notificationDetails,
    );
  }

  /// Request permission to read SMS
  Future<bool> requestSmsPermission() async {
    return await Permission.sms.request().then((PermissionStatus status) {
      if (status.isPermanentlyDenied) openAppSettings();
      return status.isGranted;
    });
  }

  /// Start SMS Receiver
  Future<void> startSmsReceiver() async {
    Fluttertoast.showToast(msg: "Activation de l'écoute des SMS en cours...");
    if (await requestSmsPermission()) {
      easySmsReceiver.listenIncomingSms(
        onNewMessage: (message) {
          String? smsBody = message.body;

          if (smsBody != null && smsBody.startsWith("Transfert effectue pour")) {
            Fluttertoast.showToast(msg: "Message reçu : $smsBody");
            handleSmsContent(smsBody);
          }

          setState(() {
            _message = smsBody ?? "Erreur de lecture du SMS.";
          });
        },
      );

      setState(() => _easySmsReceiverStatus = "Running");
    }
  }

  /// Stop SMS Receiver
  void stopSmsReceiver() {
    Fluttertoast.showToast(msg: "Arrêt de l'écoute des SMS...");
    easySmsReceiver.stopListenIncomingSms();
    setState(() => _easySmsReceiverStatus = "Stopped");
  }

  /// Handle SMS Content
  void handleSmsContent(String smsBody) {
    List<String> words = smsBody.split(' ');
    String amount = words[4];
    amount = '${int.parse(amount) * int.parse(widget.user['taux']) / 100}';

    // Appel de la fonction d'insertion dans la table epargne
    insertEpargne(widget.user['id'], amount);

    // Appel de la fonction pour demander le paiement
    requestToPay(amount);

    // Mettre à jour l'état de l'écran
    setState(() {
      _totalEpargne += double.parse(amount); // Mise à jour de la somme totale de l'épargne
    });
  }

  /// Insert Amount in 'epargne' Table
  Future<void> insertEpargne(int userId, String amount) async {
    final db = DbHelper();

    // Structure de l'objet à insérer
    Map<String, dynamic> epargne = {
      'id_user': userId,
      'montant': double.parse(amount),
    };

    try {
      // Insérer le montant dans la table 'epargne'
      await db.insertEpargne(epargne);

      // Affichage du toast en cas de succès
      Fluttertoast.showToast(msg: "Montant épargné avec succès : $amount");

      // Afficher une notification
      await showNotification(amount);
    } catch (e) {
      // Affichage du toast en cas d'échec
      Fluttertoast.showToast(msg: "Échec de l'épargne : ${e.toString()}");
    }
  }

  /// Load Total Epargne
  void _loadTotalEpargne() async {
    DbHelper dbHelper = DbHelper();
    double total = await dbHelper.getTotalEpargne();
    setState(() {
      _totalEpargne = total;
    });
  }

  /// Request Payment via API
  void requestToPay(String amount) async {
    final api = MtnMomoApi();

    if (!api.isAccessTokenValid()) await api.getAccessToken();

    final success = await api.requestToPay(
      amount: amount,
      phoneNumber: '229${widget.user["numero"]}',
    );

    Fluttertoast.showToast(
      msg: success ? "Épargne réussie !" : "Échec de l'épargne.",
    );
  }

  /// Handle Bottom Navigation
  void _onItemTapped(int index) {
    setState(() => _selectedIndex = index);
  }

  /// Refresh Page
  Future<void> _refresh() async {
    setState(() => isLoading = true);
    await Future.delayed(Duration(seconds: 2));
    setState(() => isLoading = false);
    Fluttertoast.showToast(msg: "Page rafraîchie");
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: buildAppBar(),
      body: buildBody(),
      bottomNavigationBar: buildBottomNavigationBar(),
    );
  }

  /// Build App Bar
  AppBar buildAppBar() {
    return AppBar(
      automaticallyImplyLeading: false,
      backgroundColor: const Color(0xFFAEFF7F),
      title: const Text(
        'savivi',
        style: TextStyle(color: Colors.black, fontSize: 24),
      ),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 16.0),
          child: Row(
            children: [
              Text(isSwitched ? 'On' : 'Off'),
              Switch(
                value: isSwitched,
                onChanged: (value) async {
                  setState(() => isSwitched = value);
                  setState(() => isLoading = true);
                  try {
                    value ? await startSmsReceiver() : stopSmsReceiver();
                  } catch (e) {
                    Fluttertoast.showToast(msg: "Erreur : ${e.toString()}");
                  } finally {
                    setState(() => isLoading = false);
                  }
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Build Body
  Widget buildBody() {
    return RefreshIndicator(
      onRefresh: _refresh,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Bienvenue, ${widget.user['prenom']} ${widget.user['nom']} !',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 20),
            Text('Numéro de téléphone : ${widget.user['numero']}'),
            const SizedBox(height: 10),
            Text('Taux d\'épargne : ${widget.user['taux']}%'),
            const SizedBox(height: 30),
            if (isLoading)
              const Center(
                child: CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.green),
                ),
              ),
            Center(
              child: Text(
                'Somme totale de l\'épargne : $_totalEpargne',
                style: TextStyle(fontSize: 24),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Build Bottom Navigation Bar
  BottomNavigationBar buildBottomNavigationBar() {
    return BottomNavigationBar(
      currentIndex: _selectedIndex,
      onTap: _onItemTapped,
      selectedItemColor: Colors.black,
      unselectedItemColor: Colors.grey,
      backgroundColor: const Color(0xFFAEFF7F),
      items: const [
        BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Accueil'),
        BottomNavigationBarItem(icon: Icon(Icons.money), label: 'Solde'),
        BottomNavigationBarItem(icon: Icon(Icons.settings), label: 'Paramètres'),
      ],
    );
  }
}
