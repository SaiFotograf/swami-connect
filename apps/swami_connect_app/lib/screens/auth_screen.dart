import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:file_selector/file_selector.dart';
import 'package:image_picker/image_picker.dart';
import '../services/api_service.dart';
import '../theme/swami_theme.dart';
import 'home_shell.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _picker = ImagePicker();

  // Login controllers
  final _loginMobileCtrl = TextEditingController();

  // Register controllers
  final _nameCtrl = TextEditingController();
  final _regMobileCtrl = TextEditingController();
  final _pinCtrl = TextEditingController(text: '1234');
  final _deekshaDaysCtrl = TextEditingController(text: '41');
  final _aadhaarLast4Ctrl = TextEditingController();
  final _bloodGroupCtrl = TextEditingController(text: 'O+');
  final _healthNotesCtrl = TextEditingController();
  final _nomineeNameCtrl = TextEditingController();
  final _nomineeRelCtrl = TextEditingController(text: 'Father');
  final _nomineeMobileCtrl = TextEditingController();
  final _nomineeAddrCtrl = TextEditingController();
  bool _loading = false;
  String? _photoBase64;
  String? _selectedGuruId;
  String? _aadhaarFrontBase64;
  String? _aadhaarBackBase64;
  String? _aadhaarPdfBase64;
  String? _aadhaarPdfName;
  List<dynamic> _gurus = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadGurus();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }


  Future<String?> _pickImageAsDataUri() async {
    final file = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 800,
      imageQuality: 65,
    );
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    return 'data:image/jpeg;base64,${base64Encode(bytes)}';
  }

  Uint8List? _decodeDataUri(String? uri) {
    if (uri == null || !uri.contains(',')) return null;
    try {
      return base64Decode(uri.split(',').last);
    } catch (_) {
      return null;
    }
  }

  Future<void> _editServerUrl() async {
    final ctrl = TextEditingController(text: SwamiApiService.baseUrl);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Backend Server URL'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            labelText: 'API Base URL',
            hintText: 'https://swami-connect.onrender.com/api/v1',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok == true && ctrl.text.trim().isNotEmpty) {
      await SwamiApiService.setBaseUrl(ctrl.text);
      await _loadGurus();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Server set to ${SwamiApiService.baseUrl}')),
        );
      }
    }
  }

  Future<void> _loadGurus() async {
    try {
      final list = await SwamiApiService.listGurus();
      if (!mounted) return;
      setState(() {
        _gurus = list;
        if (_selectedGuruId == null && _gurus.isNotEmpty) {
          _selectedGuruId = _gurus.first['id']?.toString();
        }
      });
    } catch (_) {}
  }
  Future<void> _doLogin() async {
    if (_loginMobileCtrl.text.trim().length < 10) {
      _toast('Enter valid 10-digit mobile number');
      return;
    }
    setState(() => _loading = true);
    try {
      await SwamiApiService.login(_loginMobileCtrl.text);
      if (!mounted) return;
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const HomeShell()));
    } catch (e) {
      _toast(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _doRegister() async {
    if (_nameCtrl.text.trim().isEmpty ||
        _regMobileCtrl.text.trim().length < 10 ||
        _nomineeNameCtrl.text.trim().isEmpty ||
        _nomineeMobileCtrl.text.trim().length < 10) {
      _toast('Please fill Swami Name, Mobile, Nominee Name & Nominee Mobile');
      return;
    }

    setState(() => _loading = true);
    try {
      await SwamiApiService.registerSwami({
        'fullName': _nameCtrl.text.trim(),
        'mobile': _regMobileCtrl.text.trim(),
        'photoUrl': _photoBase64,
        'safetyPin': _pinCtrl.text.trim().isEmpty ? '1234' : _pinCtrl.text.trim(),
        'guruId': _selectedGuruId,
        'deekshaDays': int.tryParse(_deekshaDaysCtrl.text.trim()) ?? 41,
        'aadhaarLast4': _aadhaarLast4Ctrl.text.trim(),
        'aadhaarFrontUrl': _aadhaarFrontBase64,
        'aadhaarBackUrl': _aadhaarBackBase64,
        'aadhaarPdfUrl': _aadhaarPdfBase64,
        'aadhaarPdfName': _aadhaarPdfName,
        'bloodGroup': _bloodGroupCtrl.text.trim(),
        'healthNotes': _healthNotesCtrl.text.trim(),
        'nomineeName': _nomineeNameCtrl.text.trim(),
        'nomineeRelation': _nomineeRelCtrl.text.trim(),
        'nomineeMobile': _nomineeMobileCtrl.text.trim(),
        'nomineeAddress': _nomineeAddrCtrl.text.trim(),
      });
      if (!mounted) return;
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const HomeShell()));
    } catch (e) {
      _toast(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 20, 12, 16),
              decoration: const BoxDecoration(
                color: SwamiColors.ink,
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const CircleAvatar(
                        radius: 22,
                        backgroundColor: SwamiColors.saffron,
                        child: Icon(Icons.self_improvement, color: Colors.white, size: 26),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'SWAMI CONNECT',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.1,
                              ),
                            ),
                            Text(
                              'Swamiye Saranam Ayyappa • Deeksha Companion',
                              style: TextStyle(color: Colors.white70, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: _editServerUrl,
                        icon: const Icon(Icons.settings_ethernet, color: Colors.white70),
                        tooltip: 'Configure Server URL',
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TabBar(
                    controller: _tabController,
                    indicatorColor: SwamiColors.saffron,
                    labelColor: Colors.white,
                    unselectedLabelColor: Colors.white60,
                    tabs: const [
                      Tab(text: 'Swami Login'),
                      Tab(text: 'New Registration'),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildLoginTab(),
                  _buildRegisterTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoginTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 20),
          const Text(
            'Enter Registered Mobile',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          const Text(
            'Sign in to activate live GPS tracking, Pooja reminders, Group Chat & Sannidhanam Night Guard.',
            style: TextStyle(color: SwamiColors.muted, fontSize: 13),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _loginMobileCtrl,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Mobile Number',
              prefixIcon: Icon(Icons.phone_android),
            ),
          ),
          const SizedBox(height: 20),
          ElevatedButton(
            onPressed: _loading ? null : _doLogin,
            child: _loading
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                  )
                : const Text('Login to Swami Connect'),
          ),
          const SizedBox(height: 16),
          TextButton(
            onPressed: () => _tabController.animateTo(1),
            child: const Text('New Deeksha Swami? Register with Photo, ID & Nominee →'),
          ),
        ],
      ),
    );
  }

  Widget _buildRegisterTab() {
    final photoBytes = _decodeDataUri(_photoBase64);
    final frontBytes = _decodeDataUri(_aadhaarFrontBase64);
    final backBytes = _decodeDataUri(_aadhaarBackBase64);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: GestureDetector(
              onTap: () async {
                final uri = await _pickImageAsDataUri();
                if (uri != null) setState(() => _photoBase64 = uri);
              },
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 44,
                    backgroundColor: SwamiColors.saffron.withValues(alpha: 0.15),
                    backgroundImage: photoBytes != null ? MemoryImage(photoBytes) : null,
                    child: photoBytes == null
                        ? const Icon(Icons.add_a_photo, size: 32, color: SwamiColors.saffron)
                        : null,
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Tap to Upload Swami Photo',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          _sectionTitle('1. Swami Basic Details'),
          TextField(
            controller: _nameCtrl,
            decoration: const InputDecoration(labelText: 'Swami Full Name *'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _regMobileCtrl,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'Swami Mobile Number *'),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _deekshaDaysCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Deeksha Days'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _pinCtrl,
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  decoration: const InputDecoration(
                    labelText: 'Anti-Theft PIN (4-digit)',
                    counterText: '',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_gurus.isNotEmpty)
            DropdownButtonFormField<String>(
                    isExpanded: true,
                    value: _selectedGuruId,
              decoration: const InputDecoration(labelText: 'Select Guru Swami Batch'),
              items: _gurus
                  .map(
                    (g) => DropdownMenuItem(
                      value: g['id'].toString(),
                      child: Text('${g['guruName']} (${g['batchName']})'),
                    ),
                  )
                  .toList(),
              onChanged: (v) => setState(() => _selectedGuruId = v),
            ),
          const SizedBox(height: 16),
          _sectionTitle('2. Aadhaar Card & Health Details'),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _aadhaarLast4Ctrl,
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  decoration: const InputDecoration(
                    labelText: 'Aadhaar Last 4 Digits',
                    hintText: 'XXXX',
                    counterText: '',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _bloodGroupCtrl,
                  decoration: const InputDecoration(labelText: 'Blood Group'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    const typeGroup = XTypeGroup(label: 'PDF', extensions: ['pdf']);
                    final xfile = await openFile(acceptedTypeGroups: [typeGroup]);
                    if (xfile != null) {
                      final bytes = await xfile.readAsBytes();
                      setState(() {
                        _aadhaarPdfName = xfile.name;
                        _aadhaarPdfBase64 = 'data:application/pdf;base64,${base64Encode(bytes)}';
                      });
                    }
                  },
                  icon: Icon(_aadhaarPdfName != null ? Icons.check_circle : Icons.credit_card_outlined),
                  label: Text(_aadhaarPdfName != null ? 'PDF Added ✓' : 'Upload Aadhaar PDF'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _healthNotesCtrl,
            decoration: const InputDecoration(labelText: 'Health / Allergy Notes (Optional)'),
          ),
          const SizedBox(height: 16),
          _sectionTitle('3. Nominee / Emergency Contact'),
          TextField(
            controller: _nomineeNameCtrl,
            decoration: const InputDecoration(labelText: 'Nominee Full Name *'),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _nomineeRelCtrl,
                  decoration: const InputDecoration(labelText: 'Relation *'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _nomineeMobileCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Nominee Mobile *'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _nomineeAddrCtrl,
            decoration: const InputDecoration(labelText: 'Nominee Address'),
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: _loading ? null : _doRegister,
            icon: const Icon(Icons.verified_user),
            label: Text(_loading ? 'Registering...' : 'Complete Swami Registration'),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _sectionTitle(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(
          text,
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 14,
            color: SwamiColors.deepSaffron,
          ),
        ),
      );
}