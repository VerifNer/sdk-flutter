# flutter-sdk

`verifner_flutter`: guided document and selfie capture for the VerifNer
verification API. The Flutter counterpart of `@verifner/web` and
`@verifner/react-native`.

## Public repository privacy gate

Treat this repository as public. Every pull request title and body, issue,
comment, review, commit message, branch name, changelog, release note,
screenshot, log, fixture, and test output must be safe for anyone on the
internet to read.

- Never publish customer or prospect names, organization names, contact names,
  email addresses, account, session (`ses_…`), verification (`vrf_…`) or key
  identifiers, client tokens or API keys (`vn_test_…`, `vn_live_…`,
  `vn_ct_…`), private support details, private tracker keys, or links to
  private repositories and internal tools.
- Never commit identity data: no photo of a real ID document or a real face,
  no MRZ, name, date of birth or document number read from one, in fixtures,
  tests, screenshots or logs. Use synthetic images or the ICAO specimen.
- Describe reports generically, for example "a physical-device report" or "an
  integrator", and keep anything that identifies the source out of the
  repository.
- Before posting or pushing, review the full text and every attached artifact.
  If any detail might identify a customer, person, account, or private system,
  stop and sanitize it first.
- Public GitHub content is permanent disclosure even when later edited. Treat
  this as a hard pre-publication gate, not a cleanup task.

## Engineering rules

- Read the relevant source and tests before editing.
- Ship the smallest change that fully solves the task.
- The secret key never reaches the app: the SDK only ever holds a session id
  and its client token. Never add an option that takes a secret key, and
  never bundle one in the example.
- The verdict in the app is for display; integrators decide from the webhook
  or `GET /v1/sessions/:id`. Keep the docs saying so.
- Stay in step with the React Native SDK (`VerifNer/react-native-sdk`), the
  reference for behaviour: the client's retries and timeouts, the quality
  thresholds, the copy (French is the master) and the flow. Its tests are
  ported here with the same names; a change there usually belongs here too,
  and the reverse. The copy, the country table and the face cascade are
  generated from it (`tool/sync_from_react_native.mjs`): never edit
  `lib/src/l10n/copy.dart` or `lib/src/core/country_data.dart` by hand.
- Never log, print or put in an exception message what a document says or
  what the person is: `toString()` of a key or chip data never shows values.
- Pure logic lives in `lib/src/core/` and `lib/src/api/` with tests in
  `test/`; `lib/verifner_flutter.dart` is the public API, and anything not
  exported there is private. Native code (`android/`, `ios/`) is limited to
  the photo crop and encoder, which write only to the app's private cache or
  memory; the NFC chip reader, which lives only in the separate
  `verifner_flutter_nfc` package (`nfc/`), so an app without it carries no
  NFC library or permission; and the
  system links (`VerifNerSystem`: the app's settings, the NFC settings, and
  an https link), which open nothing else. Never add other native code or a
  new dependency without a discussion first.
- The screens use `package:flutter/widgets.dart` only, never Material or
  Cupertino, and draw their icons with the package's own SVG painter
  (`lib/src/ui/svg.dart`).
- Run `dart format --set-exit-if-changed .`, `flutter analyze` and
  `flutter test` before opening a pull request.
