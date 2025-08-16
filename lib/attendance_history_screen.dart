import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class AttendanceEntry {
  final DateTime date;
  final TimeOfDay? checkIn, checkOut;
  final String status;
  final String? location;
  AttendanceEntry({
    required this.date,
    this.checkIn,
    this.checkOut,
    required this.status,
    this.location,
  });
}

class AttendanceHistoryScreen extends StatefulWidget {
  const AttendanceHistoryScreen({super.key});
  @override
  _AttendanceHistoryScreenState createState() => _AttendanceHistoryScreenState();
}

class _AttendanceHistoryScreenState extends State<AttendanceHistoryScreen> {
  DateTime? _startDate, _endDate;
  String _selectedStatus = 'All';
  final _statusOptions = ['All', 'Present', 'Absent', 'Late', 'Leave'];
  final currentUser = FirebaseAuth.instance.currentUser;

  DateTime get today => DateTime.now();
  DateTime get dayStart => DateTime(today.year, today.month, today.day);
  DateTime get dayEnd => dayStart.add(Duration(days: 1));
  DateTime get tenAM => DateTime(today.year, today.month, today.day, 10);

  /// Stream for user's historical attendance
  Stream<List<AttendanceEntry>> get attendanceStream {
    if (currentUser == null) return Stream.value([]);
    final uid = currentUser!.uid;

    return FirebaseFirestore.instance
        .collection('attendance')
        .where('userId', isEqualTo: uid)
        .orderBy('date', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map((doc) {
              final data = doc.data();
              final tsDate = data['date'] as Timestamp?;
              final tsIn = data['checkIn'] as Timestamp?;
              final tsOut = data['checkOut'] as Timestamp?;
              if (tsDate == null) return null;

              final date = tsDate.toDate();
              final ci = tsIn?.toDate();
              final co = tsOut?.toDate();
              final loc = data['location'] as String?;
              final status = data['status'] as String? ??
                  (ci != null
                      ? (ci.isAfter(tenAM) ? 'Late' : 'Present')
                      : 'Absent');

              // Apply date filters
              if (_selectedStatus != 'All' && status != _selectedStatus) return null;
              if (_startDate != null && date.isBefore(_startDate!)) return null;
              if (_endDate != null && date.isAfter(_endDate!)) return null;

              return AttendanceEntry(
                date: date,
                checkIn: ci != null ? TimeOfDay.fromDateTime(ci) : null,
                checkOut: co != null ? TimeOfDay.fromDateTime(co) : null,
                status: status,
                location: loc,
              );
            }).whereType<AttendanceEntry>().toList());
  }

  Future<void> _pickDateRange() async {
    final now = today;
    final picked = await showDateRangePicker(
      context: context,
      firstDate: dayStart.subtract(Duration(days: 365)),
      lastDate: dayStart.add(Duration(days: 365)),
      initialDateRange: (_startDate != null && _endDate != null)
          ? DateTimeRange(start: _startDate!, end: _endDate!)
          : DateTimeRange(start: dayStart.subtract(Duration(days: 7)), end: dayStart),
    );
    if (picked != null) {
      setState(() {
        _startDate = picked.start;
        _endDate = picked.end;
      });
    }
  }

  void _logout() async {
    await FirebaseAuth.instance.signOut();
    Navigator.pushReplacementNamed(context, '/');
  }

  Widget _buildRecordCard(AttendanceEntry e) {
    final dateText = DateFormat('MMMM d, yyyy').format(e.date);
    final inText = e.checkIn?.format(context) ?? '--';
    final outText = e.checkOut?.format(context) ?? '--';
    final color = {
      'Present': Colors.green,
      'Absent': Colors.red,
      'Late': Colors.orange,
      'Leave': Colors.blue,
    }[e.status] ?? Colors.grey;

    return Card(
      elevation: 2,
      margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(dateText, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          SizedBox(height: 8),
          Row(children: [
            Icon(Icons.login, color: e.status == 'Late' ? Colors.orange : Colors.green),
            SizedBox(width: 4),
            Text('In: $inText'),
            Spacer(),
            Icon(Icons.logout, color: e.checkOut == null ? Colors.red : Colors.grey),
            SizedBox(width: 4),
            Text('Out: $outText'),
          ]),
          if (e.location != null) ...[
            SizedBox(height: 8),
            Row(children: [
              Icon(Icons.location_on, size: 16, color: Colors.grey),
              SizedBox(width: 4),
              Text(e.location!, style: TextStyle(fontSize: 12, color: Colors.grey)),
            ]),
          ],
          SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(12)),
            child: Text(e.status, style: TextStyle(color: Colors.white, fontSize: 12)),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fromText = _startDate != null
        ? DateFormat('d MMM yyyy').format(_startDate!)
        : 'From';
    final toText = _endDate != null
        ? DateFormat('d MMM yyyy').format(_endDate!)
        : 'To';

    return Scaffold(
      appBar: AppBar(
        title: Text('Attendance History'),
        actions: [
          IconButton(onPressed: _logout, icon: Icon(Icons.logout)),
          IconButton(onPressed: _pickDateRange, icon: Icon(Icons.calendar_today)),
          IconButton(onPressed: _pickDateRange, icon: Icon(Icons.filter_list)),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Card(
            elevation: 1,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(children: [
                Row(children: [
                  Expanded(child: OutlinedButton(onPressed: _pickDateRange, child: Text('$fromText – $toText'))),
                  SizedBox(width: 12),
                  DropdownButton<String>(
                    value: _selectedStatus,
                    items: _statusOptions.map((s) => DropdownMenuItem(child: Text(s), value: s)).toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _selectedStatus = v);
                    },
                  ),
                ]),
                SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: ElevatedButton(
                    onPressed: () => setState(() {}),
                    child: Text('Apply Filters'),
                    style: ElevatedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
                  ),
                ),
              ]),
            ),
          ),
        ),
        Expanded(
          child: StreamBuilder<List<AttendanceEntry>>(
            stream: attendanceStream,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting)
                return Center(child: CircularProgressIndicator());
              if (snapshot.hasError)
                return Center(child: Text('Error: ${snapshot.error}'));
              final items = snapshot.data ?? [];
              if (items.isEmpty)
                return Center(child: Text('No records found'));
              return ListView.builder(
                itemCount: items.length,
                itemBuilder: (c, i) => _buildRecordCard(items[i]),
              );
            },
          ),
        ),
      ]),
    );
  }
}
