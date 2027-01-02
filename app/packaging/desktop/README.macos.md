# Alembra for macOS (early access)

Alembra is a **Knowledge Distillation & Refinement Environment**: what an IDE is to code, Alembra is to knowledge. It asks several AI models the same question, side by side. Your Distillation Model distills the best elements of their answers, and you refine that Distillation with your own knowledge and judgment into refined knowledge, better than any model's answer. Your refinements continually train the models you choose to train in your own Knowledge Cloud.

**Useful from the first question.** Many individuals will benefit immediately from Alembra's accelerated research and document generation features, long before implementing a personal or team **Knowledge Cloud**.

This is **early access**, not ready for daily use yet. You sign in with Google, and your consultations are saved in your own Google Drive, kept in step across your devices. Your [Ollama](https://ollama.com) models answer for real through the Local Model Gateway; OpenRouter Models, Knowledge Clouds and the Distillation still answer with sample text.

## What you need

* A Mac with Apple silicon (M1 or later). Intel Macs are not supported yet.
* macOS 15 Sequoia or later is recommended; earlier versions are untested.
* A Google account.

## Install and run it

1. If you have not already, open `alembra-macos-arm64.zip` to unpack it. You get this folder, with **Alembra** and this README.
2. Drag **Alembra** to your **Applications** folder.
3. Open Alembra from Applications.
4. **The first time**, macOS says it cannot verify Alembra, because early access is not signed by an Apple Developer ID yet. Choose **Done** (not **Move to Trash**). Then open **System Settings → Privacy & Security**, scroll to **Security**, choose **Open Anyway** next to Alembra, and confirm with your password or Touch ID. After that it opens normally.

   Or, in Terminal:

   ```sh
   xattr -dr com.apple.quarantine /Applications/Alembra.app
   ```

5. macOS may ask whether Alembra may find devices on your local network. The Local Model Gateway only listens on your own Mac (127.0.0.1), so either answer works.

It needs no administrator rights beyond copying it to Applications.

To update, replace Alembra in Applications with the new version. Your data is kept.

## Sign in

Alembra opens on **Sign in with Google**, which continues in your web browser. It asks only for your name, email and access to the files Alembra itself creates in your Google Drive (an `Alembra` folder), never your other files. You stay signed in until you sign out in **Account** (the person at the bottom left); the sign-in is kept in your Keychain, never in a file.

If Alembra opens on **Initial Setup** instead, this download was built without Alembra's own Google sign-in. Its steps walk you through creating a free sign-in of your own in Google Cloud. If you already set up Alembra on another computer or in a browser, answer **Yes, on another device**, and it asks only for this computer's part. To look around without signing in, choose **Non-functional UX Review**, which uses sample data and saves nothing.

## Try it

1. **Consultations** (the speech-bubble glyph in the bar on the left, or **Ctrl+Shift+C**) opens first. Type a question in the composer at the bottom and choose **Consult**: each model in the Active Roster answers in its own tab. Your On Device models answer for real; the others answer with sample text.
2. Each consultation is saved in your Google Drive as you go. Pin or archive it with the buttons on its row in Panel 2, and switch between **Active**, **Pinned** and **Archived** with the tabs on that panel's right edge. Sign in on another computer, or at [alembra.org/app](https://alembra.org/app/), to see the same consultations there.
3. Open the **Distillation** and **Refinement** tabs on the right edge of the answers. The Distillation is still sample text, and the Refinement editor is an early version.
4. Open the **Model Library** (the top glyph, or **Ctrl+Shift+M**): your models, the Roster column that decides which ones appear above the composer, and each model's details.
5. Open the **command palette** with **F1** or **Ctrl+Shift+P** and run any command by name. **Settings** is the gear at the bottom left (**Ctrl+Shift+S**), and **Settings > Keyboard Shortcuts** lists every key. Hover over a glyph in the bar on the left to see its key.

## On Device models (optional)

The app includes the **Local Model Gateway**, which it starts when it opens and stops when it closes. If [Ollama](https://ollama.com) is installed and running, the Model Library lists your Ollama models as **On Device** models: add one to the Roster and it answers your consultations, or select it and choose **Test** under **Test results**. You can also add a model from Hugging Face. Models are large downloads, often several GB, so check the size first. **Model Library: Run Local Device Doctor** in the command palette checks Ollama, your GPU and the Gateway, and says how to fix what it finds.

Without Ollama, consultations still work and are still saved; only On Device models are unavailable.

## Where it keeps things

* Your settings: `~/Library/Preferences/ai.alembra.alembra.plist`
* This computer's copy of your consultations, kept in step with your Google Drive: `~/Library/Application Support/ai.alembra.alembra/sync/`
* The Local Model Gateway's log: `~/Library/Logs/Alembra/local-model-gateway.log` (or open **Console** and look under **Log Reports**)
* The Local Model Gateway's own files: `~/Library/Application Support/alembra/local-model-gateway/`. A Hugging Face token, if you add one, goes in your Keychain, never in a file.

To remove Alembra, drag it from Applications to the Trash. Your consultations stay in your Google Drive. To clear this computer's copy and settings too, quit Alembra, run `defaults delete ai.alembra.alembra` in Terminal, and delete `~/Library/Application Support/ai.alembra.alembra/`.

## If it does not open

If macOS still refuses after **Open Anyway**, run the `xattr` command above and open it again. If another program already uses port 4001, the app finds a free port for the Local Model Gateway by itself.

## Feedback

Tell us what you like and what's missing in a [GitHub issue](https://github.com/flywheelms/alembra/issues). The version is in **About Alembra** (the logo at the top left); please include it, your system, and the Local Model Gateway log if something failed.

More about Alembra: [alembra.org](https://alembra.org). Source: [github.com/flywheelms/alembra](https://github.com/flywheelms/alembra) (BSL 1.1).
