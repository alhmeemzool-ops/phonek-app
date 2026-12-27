# PhoneK live preview (Flutter)

This is a development preview, not a production deployment.

## One-time setup

1. Open the repository on GitHub.
2. Create a Codespace from the `feat/live-flutter-preview` branch (or from `main` after this change is merged).
3. Wait for the container setup and `flutter pub get` to finish.
4. In VS Code, open **Run and Debug** and select **PhoneK - Live Web Preview**.
5. Start the configuration. Allow port 8080 to be forwarded and open the forwarded preview URL.

## Daily use

- Edit and save Dart files in the Codespace.
- The Flutter extension is configured to hot-reload on save.
- The browser preview should reflect supported UI changes within seconds; a full APK build is not needed for each visual edit.
- If hot reload does not apply a change, use **Hot Restart** from the debug toolbar. Changes to native Android code, plugins, permissions, signing, or Android-only behavior still require an Android build/device test.

## Important differences

- The preview runs Flutter Web, while the shipped product is Android. It uses the same Dart UI and business code where supported, but browser behavior is not identical to Android.
- Native-only features (FCM push delivery, Android notifications, secure storage behavior, camera/gallery integrations, maps, file handling, and platform permissions) must be verified on a real Android build.
- Never use the web preview as the only release check. Run tests and validate the final APK before publishing.
- Codespaces availability and included usage depend on the GitHub account plan. Starting a Codespace may consume the account's included quota or incur charges after it is exceeded. Stop the Codespace when finished.

## Start from terminal (fallback)

```bash
flutter run -d web-server --web-hostname 0.0.0.0 --web-port 8080
```

This fallback serves the preview. For automatic hot reload on save, prefer the VS Code **Run and Debug** configuration above.
