# verifner_flutter example

The guided flow in an app. The app never holds a secret key: open a session
with your **test** key on your server, or with curl:

```sh
curl -s https://api.verifner.com/v1/sessions \
  -H "Authorization: Bearer $VERIFNER_TEST_KEY" \
  -H 'content-type: application/json' -d '{}'
```

then pass its `id` and `client_token` (single use, 15 minutes):

```sh
flutter run \
  --dart-define=VERIFNER_SESSION_ID=ses_… \
  --dart-define=VERIFNER_CLIENT_TOKEN=vn_ct_…
```

`VERIFNER_API_URL` defaults to `https://api.verifner.com`. The example asks
for the chip when the app is built with the NFC reader (see `../docs/nfc.md`)
and skips it otherwise.

The native side's on-device tests run here too:

```sh
flutter test integration_test   # with a device, emulator or simulator attached
```

The photos they cut are synthetic (`../tool/make_crop_fixtures.py`).
