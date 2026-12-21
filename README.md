# CRM Sales App (Flutter + Firebase)

This is the app for the sales team. It has sign-up, login and forgot password. The dashboard shows call stats and lead status counts. Agents see the leads assigned to them, can add new leads and can call straight from the app. After every call they fill in an update with a status, a note and the call recording.

The admin side is a separate app, **crm_admin**. Both apps connect to the **same Firebase project**. The Firebase setup steps are in the admin app's README, and the same rules files are in `firebase/` here.

```
lib/
├── core/        models, validators, error messages, theme, shared widgets
├── services/    auth, leads, call logs, dialer, recording_finder
├── providers/   auth, leads, call logs, active call (provider)
├── screens/     auth/, dashboard/, leads/, call/
└── widgets/
```

## Run

```bash
cd crm_user
flutter create . --project-name crm_user --org com.yourcompany --platforms android,ios
rm test/widget_test.dart
flutterfire configure         # same Firebase project as the admin app
flutter pub get
flutter run
```

In `android/app/build.gradle.kts`, set `minSdk = 24`.

Add these to `android/app/src/main/AndroidManifest.xml`, above `<application>`:

```xml
<uses-permission android:name="android.permission.CALL_PHONE" />
<uses-permission android:name="android.permission.READ_PHONE_STATE" />
<uses-permission android:name="android.permission.READ_MEDIA_AUDIO" />
<uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" android:maxSdkVersion="32" />
<uses-permission android:name="android.permission.MANAGE_EXTERNAL_STORAGE" />
<uses-feature android:name="android.hardware.telephony" android:required="false" />
```

Also add `android:requestLegacyExternalStorage="true"` to the `<application>` tag. It's only needed on Android 10.

## Call flow

1. **Before the call**, the app checks whether this phone's call recordings can be picked up. If they can't, a dialog says why and how to fix it:
   - **No permission**: the agent hasn't allowed access to audio files. The dialog has an *Open settings* button.
   - **Recordings not visible**: many phones (Xiaomi, Vivo and others) hide call recordings from apps. The *Allow* button opens the "All files access" page. After the agent turns it on, the app checks again and dials.
   - **Recording not found**: auto call recording is off, or the phone's dialer keeps recordings private, as Pixel and Google Phone do.
   - **Not supported**: iPhone.

   The agent can cancel or tap *Call anyway*. Ticking *Don't show this again* stops the dialog on that phone.
2. The call is placed directly, and `phone_state` detects when it ends. Android doesn't tell apps when an outgoing call is answered, so the duration includes ringing time.
3. The app looks for the recording for up to about 12 seconds after the call, because some dialers save it late. It checks the known vendor folders and any folder with "call" in its name. If those have nothing, it scans the whole phone for an audio file written during the call, then remembers that folder so the next call goes straight to it. That covers brands with unusual folder names, like Tecno, Infinix and itel. Then it opens the update screen with the recording already attached. The agent picks Hot / Follow-up / Converted / Drop, writes a note and saves. If no recording was found, the agent can tap **Search again**, or **Choose** from a list of the phone's recent call recordings. A tag marks the one that matches this call. *Browse other files* is a last resort.
4. The recording is saved in Firestore in pieces of about 750 KB (max 10 MB per recording), so the free Spark plan is enough. The call log and the lead update are saved in one batch, and if that fails, the uploaded pieces are deleted. In the admin app, the call shows up under **Calls → To review**.

### Why the app doesn't record the call itself

Since Android 10, a normal app gets silence if it tries to record during a phone call. Only system apps can capture call audio. Most phones sold in India (Samsung, Xiaomi/Redmi/Poco, Vivo, Oppo, Realme, OnePlus) record calls in their built-in dialer, so this app picks up that file. `services/recording_finder.dart` lists the folders it checks.

**For testing:** open the Phone app, go to Settings → Call recording, and turn on auto record for all calls.

**About "All files access":** `MANAGE_EXTERNAL_STORAGE` is fine for an internal or company app and for this demo. Google Play only allows it for apps it approves, so a Play Store release would need that review or a different way to get the recordings.
