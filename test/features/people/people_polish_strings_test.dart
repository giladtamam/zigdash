// The People polish strings (docs/design/people-polish.md), in English and
// Hebrew: what the screens say, checked once here.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/l10n/app_localizations.dart';

void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  final he = lookupAppLocalizations(const Locale('he'));

  test('change 2: a busy press was just pressed', () {
    expect(en.peoplePressBusy, 'Just pressed');
    expect(he.peoplePressBusy, 'נלחץ הרגע');
  });

  test('change 2: the Limits chips name the hour and the day', () {
    expect(en.peopleLimitsChip(12, 60), '12/h · 60/day');
    expect(he.peopleLimitsChip(12, 60), '12 בשעה · 60 ביום');
  });

  test('change 2: with remote control off, the button turns it on', () {
    expect(en.remoteSetUp, 'Turn on remote control');
  });

  test('change 5: a removed phone is told without the old name', () {
    expect(en.peopleRevoked, 'This phone was removed.');
    expect(he.peopleRevoked, 'הטלפון הזה הוסר.');
  });

  test('change 3: a new code', () {
    expect(en.peopleCodeAgain, 'Send a new code');
    expect(he.peopleCodeAgain, 'שליחת קוד חדש');
  });

  test('change 1: search, nobody found, ended links; the members heading', () {
    expect(en.peopleSearch, 'Search');
    expect(he.peopleSearch, 'חיפוש');
    expect(en.peopleSearchNone, 'Nobody found');
    expect(he.peopleSearchNone, 'לא נמצא אף אחד');
    expect(en.peopleLinksEnded, 'Ended links');
    expect(he.peopleLinksEnded, 'קישורים שהסתיימו');
    expect(en.peopleMembersList, 'Members', reason: 'not "People" twice on one screen');
    expect(he.peopleMembersList, 'אנשים');
  });
}
