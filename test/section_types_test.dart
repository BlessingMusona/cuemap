import 'package:cuemap/section_types.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('numbered families preserve legacy keys and support new numbers', () {
    expect(numberedSection('Verse', 12), 'Verse 12');
    expect(sectionFamily('Verse 4'), 'Verse');
    expect(sectionFamily('Instrumental 15'), 'Instrumental');
    expect(sectionFamily('Custom 2'), isNull);
    expect(sectionAbbreviation('Verse 12', {}), 'V12');
    expect(sectionAbbreviation('Bridge 3', {}), 'B3');
    expect(sectionAbbreviation('Chorus 2', {'Chorus': 'Ch'}), 'Ch2');
    expect(sectionAbbreviation('Verse 2', {'Verse 2': 'Vb'}), 'Vb');
    expect(sectionAbbreviation('Custom 2', {}), 'Custom 2');
    expect(sectionAbbreviation('Refrain 5', {}), 'Rf5');
  });
  test('roadmap custom labels are valid strings only', () {
    expect(roadmapSectionLabels({'section_labels': {'Response': 'Rsp', 'bad': 12}}), {'Response': 'Rsp'});
  });
}
