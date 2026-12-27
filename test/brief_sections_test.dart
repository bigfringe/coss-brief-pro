import 'package:coss_brief_pro/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Retains first aid, welfare, verification notes and other details', () {
    final result = briefSections(const {
      '11:0': 'A. Person',
      '11:1': 'Van 2',
      '11:2': 'Confirm local arrangements',
      '11:3': 'Welfare cabin',
      'extra:11:4': 'Additional detail',
    }, {});
    expect(result[headings[11]]!.map((item) => item.detail), [
      'A. Person', 'Van 2', 'Confirm local arrangements', 'Welfare cabin',
      'Additional detail',
    ]);
  });

  test('Excludes crossed entries and their extra notes', () {
    final result = briefSections(const {
      '1:0': 'TEST', '1:3': 'Hidden', 'extra:1:3': 'Also hidden',
      '1:4': '  ', 'extra:1:4': 'Additional work note',
    }, {'1:3'});
    expect(result[headings[1]]!.map((item) => item.detail),
        ['TEST', 'Additional work note']);
  });

  test('Preserves punctuation, numbers and line status separately', () {
    final items = briefSections(const {
      '1:6': 'Line A', '1:7': 'Line B',
      '1:1': '01M 09Y', 'extra:1:1': 'Ref. 12/3-B',
    }, {})[headings[1]]!;
    expect(items.first.detail, '01M 09Y\nRef. 12/3-B');
    expect(items[1].label, 'Blocked lines at site');
    expect(items[2].label, 'Open lines at site');
  });
}
