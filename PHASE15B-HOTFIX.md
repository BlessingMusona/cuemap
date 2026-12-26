# CueMap Phase 15B compile hotfix

The first navigation package omitted the private _CueEditorDialog class and
its State class. This hotfix restores those two original classes from the
Phase 11B editor, including the musical instructions, preset cue and bars
inputs. It retains the Phase 15B bottom navigation, dashboard return route,
personal design, local storage keys, shared saves and PDF export. It also
cleans a few local setlist cast warnings.

Install after applying the Phase 15B navigation update. Stop a running Flutter
process, then unzip into your existing CueMap project. There are no database
or dependency changes. Run:

```bash
flutter test test/personal_navigation_test.dart
flutter run -d linux
```

The test includes a section properties dialog regression check in addition to
the navigation tests. Static checks compare original declared editor classes,
verify the restored class is identical to its original source, and verify ZIP
integrity. Flutter is not installed in the preparation environment, so these
tests still need to run on the development computer. Existing lint warnings
and deprecation notices are unrelated to the missing class.
