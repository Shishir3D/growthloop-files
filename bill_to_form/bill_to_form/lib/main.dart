import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:io';
import 'dart:convert';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter/services.dart'; 

// Replace with your actual API Key
const String _apiKey = "AIzaSyCh9AR1HyRWmjKzVLzUMI5mx2LKFlfIudo"; 

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Invoice Extractor',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.blueAccent,
          foregroundColor: Colors.white,
          elevation: 4,
        ),
        cardTheme: CardThemeData(
          elevation: 2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
        ),
        textTheme: const TextTheme(
          headlineSmall: TextStyle(
              fontSize: 20, fontWeight: FontWeight.bold, color: Colors.blueGrey),
          bodyLarge: TextStyle(fontSize: 16, color: Colors.black87),
          bodyMedium: TextStyle(fontSize: 14, color: Colors.black54),
        ),
        floatingActionButtonTheme: const FloatingActionButtonThemeData(
          backgroundColor: Colors.blueAccent,
          foregroundColor: Colors.white,
        ),
      ),
      home: const InvoiceExtractorScreen(),
    );
  }
}

class InvoiceExtractorScreen extends StatefulWidget {
  const InvoiceExtractorScreen({super.key});

  @override
  State<InvoiceExtractorScreen> createState() => _InvoiceExtractorScreenState();
}

class _InvoiceExtractorScreenState extends State<InvoiceExtractorScreen> {
  File? _imageFile;
  Map<String, dynamic>? _extractedData;
  bool _isLoading = false;
  String? _errorMessage;

  final ImagePicker _picker = ImagePicker();
  late GenerativeModel _model;

  @override
  void initState() {
    super.initState();
    _model = GenerativeModel(model: 'gemini-2.5-pro', apiKey: _apiKey);
  }

  Future<void> _pickImage(ImageSource source) async {
    // Request camera permission if picking from camera
    if (source == ImageSource.camera) {
      var status = await Permission.camera.request();
      if (!status.isGranted) {
        setState(() {
          _errorMessage = "Camera permission not granted.";
        });
        return;
      }
    }

    final pickedFile = await _picker.pickImage(source: source);
    if (pickedFile != null) {
      setState(() {
        _imageFile = File(pickedFile.path);
        _extractedData = null; // Clear previous data
        _errorMessage = null; // Clear previous error
      });
    }
  }
Future<void> _extractInvoiceData() async {
  if (_imageFile == null) {
    setState(() {
      _errorMessage = "Please select an image first.";
    });
    return;
  }

  setState(() {
    _isLoading = true;
    _errorMessage = null;
  });

  try {
    final Uint8List imageBytes = await _imageFile!.readAsBytes();

    // ✅ Correct structure for Gemini API call
    final content = [
      Content.multi([
        TextPart("""
        Extract the following invoice data from the image and return it as a JSON object.
        The JSON object should have the following keys:
        - "vendor_name"
        - "invoice_date" (format YYYY-MM-DD)
        - "subtotal"
        - "vat_amount"
        - "total_amount"
        - "line_items" (array of {description, quantity, unit_price, line_total})

        If a value is missing, use null.
        Output *only* the JSON — no markdown, no explanations.
        """),
        DataPart('image/jpeg', imageBytes), // ✅ Correct argument order
      ]),
    ];

    // Try generating content
    final response = await _model.generateContent(content);

    if (response.text != null && response.text!.isNotEmpty) {
      String jsonString = response.text!.trim();

      // Clean markdown wrappers if present
      if (jsonString.startsWith('```json')) {
        jsonString = jsonString.substring(7);
      }
      if (jsonString.endsWith('```')) {
        jsonString = jsonString.substring(0, jsonString.length - 3);
      }

      setState(() {
        _extractedData = jsonDecode(jsonString.trim());
      });
    } else {
      setState(() {
        _errorMessage = "No data extracted from the invoice.";
      });
    }
  } on GenerativeAIException catch (e) {
    // Handle Gemini API overloads or other server errors
    if (e.message.contains("503")) {
      setState(() {
        _errorMessage = "Gemini model is overloaded. Retrying with backup model...";
      });

      // ✅ fallback to a lighter model
      final backupModel = GenerativeModel(model: 'gemini-2.0-flash-lite', apiKey: _apiKey);
      final Uint8List imageBytes = await _imageFile!.readAsBytes();
      final backupResponse = await backupModel.generateContent([
        Content.multi([
          TextPart("Extract invoice data as JSON."),
          DataPart('image/jpeg', imageBytes),
        ]),
      ]);

      if (backupResponse.text != null && backupResponse.text!.isNotEmpty) {
        setState(() {
          _extractedData = jsonDecode(backupResponse.text!.trim());
        });
      } else {
        setState(() {
          _errorMessage = "Backup model also returned no data.";
        });
      }
    } else {
      setState(() {
        _errorMessage = "API Error: ${e.message}";
      });
    }
  } catch (e) {
    setState(() {
      _errorMessage = "Error extracting data: $e";
    });
  } finally {
    setState(() {
      _isLoading = false;
    });
  }
}

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Invoice Data Extractor'),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Zoomable and Pannable Image Viewer
            Container(
              height: 300, // Fixed height for the interactive viewer
              color: Colors.grey[200],
              child: _imageFile == null
                  ? Icon(Icons.image, size: 80, color: Colors.grey[400])
                  : InteractiveViewer(
                      boundaryMargin: const EdgeInsets.all(20.0),
                      minScale: 0.1,
                      maxScale: 4.0,
                      child: Image.file(_imageFile!, fit: BoxFit.contain),
                    ),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _pickImage(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt),
                    label: const Text('Take Photo'),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _pickImage(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library),
                    label: const Text('Pick from Gallery'),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _isLoading
                ? const Center(child: CircularProgressIndicator())
                : ElevatedButton.icon(
                    onPressed: _imageFile != null ? _extractInvoiceData : null,
                    icon: const Icon(Icons.analytics),
                    label: const Text('Extract Invoice Data'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      textStyle: const TextStyle(fontSize: 16),
                    ),
                  ),
            if (_errorMessage != null)
              Padding(
                padding: const EdgeInsets.only(top: 16.0),
                child: Text(
                  _errorMessage!,
                  style: const TextStyle(color: Colors.red, fontSize: 16),
                  textAlign: TextAlign.center,
                ),
              ),
            const SizedBox(height: 30),
            if (_extractedData != null)
              InvoiceTableDisplay(data: _extractedData!), // Use the new tabular display
          ],
        ),
      ),
    );
  }
}

// New widget for tabular display
class InvoiceTableDisplay extends StatelessWidget {
  final Map<String, dynamic> data;

  const InvoiceTableDisplay({super.key, required this.data});

  String _formatCurrency(dynamic amount) {
    if (amount == null) return 'N/A';
    try {
      // Ensure it's a number before formatting
      final numValue = (amount is String) ? num.tryParse(amount) : amount;
      if (numValue == null) return 'N/A';
      return NumberFormat.currency(symbol: 'Rs.', decimalDigits: 2).format(numValue);
    } catch (e) {
      return amount.toString(); // Fallback
    }
  }

  String _formatDate(dynamic dateString) {
    if (dateString == null) return 'N/A';
    try {
      // Handle the 'DD-MM-YY' format from the example image
      final parts = dateString.split('-');
      if (parts.length == 3) {
        int day = int.parse(parts[0]);
        int month = int.parse(parts[1]);
        int year = int.parse(parts[2]);
        // Adjust year for 2-digit format (e.g., '12' -> 2012)
        if (year < 100) year += 2000;
        final dateTime = DateTime(year, month, day);
        return DateFormat.yMMMd().format(dateTime);
      }
      final dateTime = DateTime.parse(dateString);
      return DateFormat.yMMMd().format(dateTime); // e.g., Oct 26, 2023
    } catch (e) {
      return dateString.toString(); // Return as is if parsing fails
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lineItems = data['line_items'] as List<dynamic>? ?? [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Invoice Summary', style: theme.textTheme.headlineSmall),
        const Divider(height: 10, thickness: 1),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildSummaryRow('Vendor Name', data['vendor_name'] ?? 'N/A'),
                _buildSummaryRow('Invoice Date', _formatDate(data['invoice_date'])),
                _buildSummaryRow('Subtotal', _formatCurrency(data['subtotal'])),
                _buildSummaryRow('VAT Amount', _formatCurrency(data['vat_amount'])),
                _buildSummaryRow('Total Amount', _formatCurrency(data['total_amount'])),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text('Line Items', style: theme.textTheme.headlineSmall),
        const Divider(height: 10, thickness: 1),
        if (lineItems.isEmpty)
          const Text('No line items found.', style: TextStyle(fontStyle: FontStyle.italic)),
        if (lineItems.isNotEmpty)
          Card(
            child: SingleChildScrollView( // Allow horizontal scrolling for the table
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columnSpacing: 16,
                dataRowHeight: 48,
                headingRowHeight: 56,
                headingTextStyle: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.primary,
                ),
                columns: const [
                  DataColumn(label: Text('Description')),
                  DataColumn(label: Text('Qty'), numeric: true),
                  DataColumn(label: Text('Unit Price'), numeric: true),
                  DataColumn(label: Text('Line Total'), numeric: true),
                ],
                rows: lineItems.map<DataRow>((item) {
                  return DataRow(
                    cells: [
                      DataCell(Text(item['description'] ?? 'N/A')),
                      DataCell(Text(item['quantity']?.toString() ?? 'N/A')),
                      DataCell(Text(_formatCurrency(item['unit_price']))),
                      DataCell(Text(_formatCurrency(item['line_total']))),
                    ],
                  );
                }).toList(),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildSummaryRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w400)),
        ],
      ),
    );
  }
}