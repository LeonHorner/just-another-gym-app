#!/usr/bin/env node
// Fails when app code shows a text or date without the language selected in the
// settings. Such texts would keep the old language after a language change.
//
// Usage: node tools/app-texts/check-app-texts.mjs

import { readdirSync, readFileSync } from 'node:fs';
import { dirname, join, relative } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const directories = ['App/Sources', 'App/SharedLiveActivity', 'App/LiveActivity'];
// Contains the shared lookup itself.
const lookupFile = 'App/SharedLiveActivity/LocalizedText.swift';

const views =
  'Text|Button|Label|Section|Toggle|TextField|SecureField|Picker|DatePicker|Stepper|Menu|Link|NavigationLink|' +
  'LabeledContent|ContentUnavailableView|GroupBox|DisclosureGroup|ProgressView|Tab';
const modifiers =
  'navigationTitle|navigationSubtitle|alert|confirmationDialog|help|' +
  'accessibilityLabel|accessibilityHint|accessibilityValue|accessibilityAction';

const rules = [
  {
    pattern: /\bString\(\s*localized:|\bNSLocalizedString\(|\.localizedString\(forKey:/g,
    message: 'use String(appLocalized:), or LocalizedText in the Live Activity',
  },
  {
    // Three letters or more, so that units and symbols such as "kg" stay allowed.
    pattern: new RegExp(`(?:\\b(?:${views})|\\.(?:${modifiers}))\\(\\s*"(?=[^"\\\\]*\\p{L}{3})`, 'gu'),
    message: 'wrap the text in String(appLocalized:)',
  },
  {
    pattern: /\.formatted\((?:\s*\)|\s*(?:date|time):|\s*\.dateTime(?![^\n]*\.locale\())/g,
    message: 'use AppFormatting.formatDate, or add .locale(AppFormatting.dateLocale)',
  },
];

export function findViolations(source) {
  // Blanks out comment lines but keeps the line numbers.
  const code = source.replace(/^[ \t]*\/\/.*$/gm, '');
  return rules
    .flatMap(({ pattern, message }) =>
      [...code.matchAll(pattern)].map((match) => ({
        line: code.slice(0, match.index).split('\n').length,
        message,
      })),
    )
    .sort((a, b) => a.line - b.line);
}

function swiftFiles(directory) {
  return readdirSync(directory, { recursive: true, withFileTypes: true })
    .filter((entry) => entry.isFile() && entry.name.endsWith('.swift'))
    .map((entry) => join(entry.parentPath, entry.name));
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  let count = 0;
  for (const file of directories.flatMap((directory) => swiftFiles(join(root, directory)))) {
    const path = relative(root, file).replaceAll('\\', '/');
    if (path === lookupFile) continue;
    for (const { line, message } of findViolations(readFileSync(file, 'utf8'))) {
      console.error(`${path}:${line}: ${message}`);
      count += 1;
    }
  }
  if (count > 0) process.exit(1);
  console.log('All app texts follow the app language.');
}
