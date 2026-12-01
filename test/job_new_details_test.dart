import 'package:flutter_test/flutter_test.dart';
import 'package:karigar_app/main.dart';

/// A job as the server sends it since 1 December.
Job job(Map<String, dynamic> details) => Job(
  'Block Printer',
  'Block Printing',
  'Ramesh Textiles',
  'Malviya Nagar, Jaipur, Rajasthan',
  '₹18,000 / monthly',
  '0',
  2,
  const [],
  '',
  details: details,
);

void main() {
  test('only the server says a job is urgent', () {
    expect(job({'hiring_urgency': 'immediate'}).isUrgent, isFalse);
    expect(job({'urgent': false}).isUrgent, isFalse);
    expect(job({'urgent': true}).isUrgent, isTrue);
  });

  test('qualification, certification and joining time are listed', () {
    final listed = job({
      'qualifications': ['10th pass', 'Not required'],
      'certifications': ['NSQF certificate'],
      'hiring_urgency': 'soon',
    });

    final english = JobRequirements.rows(listed, language: 'en');
    expect(
      english,
      containsAll([
        (label: 'Qualification', value: '10th pass, Not required'),
        (label: 'Certification', value: 'NSQF certificate'),
        (label: 'When to join', value: 'Within 1–2 weeks'),
      ]),
    );
    final hindi = JobRequirements.rows(listed, language: 'hi');
    expect(hindi, contains((label: 'When to join', value: '1–2 हफ़्ते में')));
    expect(
      JobRequirements.rows(
        job({'hiring_urgency': 'asap'}),
        language: 'hinglish',
      ),
      contains((label: 'When to join', value: 'Jaldi se jaldi')),
    );
  });

  test('a bonus range shows both ends', () {
    final ranged = job({
      'incentive_min': '1000.00',
      'incentive_max': '2500.00',
      'incentive_type': 'Overtime',
    });

    expect(
      JobRequirements.incentiveLabel(ranged, language: 'en'),
      '+ Bonus ₹1,000 – ₹2,500 a month · Overtime',
    );
    expect(
      JobRequirements.incentiveLabel(ranged, language: 'hi'),
      '+ महीने में ₹1,000 – ₹2,500 बोनस · Overtime',
    );
    // A job with only the upper end keeps "up to", without the ".00".
    expect(
      JobRequirements.incentiveLabel(
        job({'incentive_max': '2000.00'}),
        language: 'en',
      ),
      '+ Bonus up to ₹2,000 a month',
    );
  });

  test('a fee shows the amount, the reason and who is paid', () {
    final other = job({
      'worker_fee_amount': '500.00',
      'worker_fee_purpose_label': 'Other',
      'worker_fee_note': 'Safety kit deposit',
      'worker_fee_receiver_label': 'Contractor / Agent',
    });

    expect(JobRequirements.feeAmount(other), '₹500');
    expect(JobRequirements.feeRows(other, language: 'en'), [
      (label: 'Amount', value: '₹500'),
      (label: 'Reason', value: 'Safety kit deposit'),
      (label: 'Paid to', value: 'Contractor / Agent'),
    ]);
    expect(
      JobRequirements.feeRows(
        job({
          'worker_fee_amount': '1500.00',
          'worker_fee_purpose_label': 'Security deposit',
        }),
        language: 'hi',
      ),
      [
        (label: 'Amount', value: '₹1,500'),
        (label: 'Reason', value: 'सिक्योरिटी डिपॉज़िट'),
      ],
    );
    expect(JobRequirements.feeRows(job({}), language: 'en'), isEmpty);
    expect(JobRequirements.feeAmount(job({})), '');
  });

  test('company contact shows only when the job shares it', () {
    expect(
      JobRequirements.contactRows(job({'contact_name': 'Ramesh'})),
      isEmpty,
    );
    expect(
      JobRequirements.contactRows(
        job({
          'contact_name': 'Ramesh',
          'contact_designation': 'Owner',
          'contact_company': 'Ramesh Textiles',
          'contact_email': 'hr@ramesh.in',
          'contact_address': '12 Industrial Area, Jaipur',
        }),
      ),
      [
        (label: 'Contact', value: 'Ramesh · Owner'),
        (label: 'Company', value: 'Ramesh Textiles'),
        (label: 'Email', value: 'hr@ramesh.in'),
        (label: 'Address', value: '12 Industrial Area, Jaipur'),
      ],
    );
  });
}
