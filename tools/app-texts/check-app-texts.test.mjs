import assert from 'node:assert/strict';
import test from 'node:test';

import { findViolations } from './check-app-texts.mjs';

const rejected = [
  'Text(String(localized: "Rest"))',
  'String(\n    localized: "Rest"\n)',
  'NSLocalizedString("Rest", comment: "")',
  'Text("Rest finished")',
  'Button("Skip") {}',
  '.navigationTitle("Plans")',
  '.accessibilityLabel("Close")',
  'date.formatted(date: .abbreviated, time: .omitted)',
  'date.formatted()',
  'date.formatted(.dateTime.month(.wide))',
];

const accepted = [
  'Text(String(appLocalized: "Rest"))',
  'Text(text("Rest", state))',
  'Text("kg")',
  'Text("+15 s")',
  'Text("\\(completed)/\\(total)")',
  '// String(localized:) keeps the launch language',
  'AppFormatting.formatDate(date, date: .abbreviated, time: .omitted)',
  'date.formatted(.dateTime.month(.wide).locale(AppFormatting.dateLocale))',
  'static let title: LocalizedStringResource = "Skip Rest Timer"',
];

for (const source of rejected) {
  test(`rejects ${JSON.stringify(source)}`, () => {
    assert.equal(findViolations(source).length, 1);
  });
}

for (const source of accepted) {
  test(`accepts ${JSON.stringify(source)}`, () => {
    assert.deepEqual(findViolations(source), []);
  });
}

test('reports the line of a violation after a comment', () => {
  assert.equal(findViolations('// comment\nlet a = 1\nText("Rest finished")')[0].line, 3);
});
