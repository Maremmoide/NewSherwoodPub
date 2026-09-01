import 'package:flutter/material.dart';
import '../services/settings_service.dart';

class ImpostazioniStampantiScreen extends StatefulWidget {
  const ImpostazioniStampantiScreen({super.key});

  @override
  State<ImpostazioniStampantiScreen> createState() => _ImpostazioniStampantiScreenState();
}

class _ImpostazioniStampantiScreenState extends State<ImpostazioniStampantiScreen> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _ipCucinaController = TextEditingController();
  final TextEditingController _ipBarController = TextEditingController();

  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _caricaValoriAttuali();
  }

  Future<void> _caricaValoriAttuali() async {
    final impostazioni = await SettingsService.caricaImpostazioniStampanti();
    if (!mounted) return;
    setState(() {
      _ipCucinaController.text = impostazioni['ipCucina'] ?? '';
      _ipBarController.text = impostazioni['ipBar'] ?? '';
      _loading = false;
    });
  }

  @override
  void dispose() {
    _ipCucinaController.dispose();
    _ipBarController.dispose();
    super.dispose();
  }

  String? _validaIp(String? value) {
    final v = (value ?? '').trim();
    if (v.isEmpty) return "Campo obbligatorio";

    final regex = RegExp(r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$');
    final match = regex.firstMatch(v);
    if (match == null) return "Formato non valido (es. 192.168.1.200)";

    for (int i = 1; i <= 4; i++) {
      final ottetto = int.tryParse(match.group(i)!) ?? -1;
      if (ottetto < 0 || ottetto > 255) return "Ogni numero deve essere tra 0 e 255";
    }
    return null;
  }

  Future<void> _salva() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _saving = true);
    try {
      await SettingsService.salvaImpostazioniStampanti(
        ipCucina: _ipCucinaController.text,
        ipBar: _ipBarController.text,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Impostazioni salvate."), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Errore durante il salvataggio: $e"), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Impostazioni Stampanti", style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Form(
                  key: _formKey,
                  child: ListView(
                    children: [
                      const Text(
                        "Indirizzo IP di rete delle due stampanti termiche. Va cambiato solo "
                        "se sostituisci una stampante o cambi router: di solito l'IP attuale si "
                        "trova stampando lo scontrino di configurazione direttamente dalla "
                        "stampante (di solito tenendo premuto il tasto FEED all'accensione).",
                        style: TextStyle(color: Colors.grey),
                      ),
                      const SizedBox(height: 24),
                      TextFormField(
                        controller: _ipCucinaController,
                        decoration: const InputDecoration(
                          labelText: "IP Stampante Cucina",
                          hintText: "192.168.1.200",
                          prefixIcon: Icon(Icons.restaurant),
                          border: OutlineInputBorder(),
                        ),
                        validator: _validaIp,
                      ),
                      const SizedBox(height: 20),
                      TextFormField(
                        controller: _ipBarController,
                        decoration: const InputDecoration(
                          labelText: "IP Stampante Bar",
                          hintText: "192.168.1.222",
                          prefixIcon: Icon(Icons.local_bar),
                          border: OutlineInputBorder(),
                        ),
                        validator: _validaIp,
                      ),
                      const SizedBox(height: 32),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          icon: _saving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Icon(Icons.save),
                          label: Text(_saving ? "Salvataggio..." : "Salva"),
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(double.infinity, 50),
                          ),
                          onPressed: _saving ? null : _salva,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
