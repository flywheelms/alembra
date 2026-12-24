# Alembra desktop preview for macOS

Alembra asks several AI models the same question, side by side. Your model summarizes the best elements of their answers, and you refine that Summary with your own knowledge and judgment into refined knowledge, better than any model's answer. Your refinements continually train your own AI model. This is the **UX preview**: the planned interface with sample data, so you can try the design and tell us what you think. It is not ready for daily use yet.

## What you need

* A Mac with Apple silicon (M1 or later). Intel Macs are not supported yet.
* macOS 15 Sequoia or later is recommended; earlier versions are untested.

## Install and run it

1. If you have not already, open `alembra-macos-arm64.zip` to unpack it. You get this folder, with **Alembra** and this README.
2. Drag **Alembra** to your **Applications** folder.
3. Open Alembra from Applications.
4. **The first time**, macOS says it cannot verify Alembra, because the preview is not signed by an Apple Developer ID yet. Choose **Done** (not **Move to Trash**). Then open **System Settings → Privacy & Security**, scroll to **Security**, choose **Open Anyway** next to Alembra, and confirm with your password or Touch ID. After that it opens normally.

   Or, in Terminal:

   ```sh
   xattr -dr com.apple.quarantine /Applications/Alembra.app
   ```

5. macOS may ask whether Alembra may find devices on your local network. The Local Model Gateway only listens on your own Mac (127.0.0.1), so either answer works.

It needs no administrator rights beyond copying it to Applications, and no account.

To update, replace Alembra in Applications with the new version. Your data is kept.

## Try it

The preview shows the planned interface with sample data. Nothing you do here reaches a Frontier SaaS model or a Knowledge Cloud yet, so try anything.

1. **Roster Consultation** (the speech-bubble glyph in the bar on the left) opens first. Type a question in the composer at the bottom and choose **Consult**: each model in the Active Roster answers in its own tab.
2. Open the **Summary** and **Refinement** tabs on the right edge. Highlight the parts of the answers you agree with, then build a **Refinement** from them with your own knowledge and judgment, and save it.
3. Open the **Model Inventory** (the top glyph in the bar on the left): the models, the Roster column that decides which ones appear above the composer, and each model's details.
4. Open the **command palette** with **F1** or **Ctrl+Shift+P** and run any command by name. **Settings** is the gear at the bottom left.
5. Visit the other views in the bar on the left. Most show a release badge for when they are planned.

## On Device models (optional)

The app includes the **Local Model Gateway**, which it starts when it opens and stops when it closes. If [Ollama](https://ollama.com) is installed and running, the Model Inventory lists your own Ollama models as **On Device** models next to the sample ones: select one, choose **Test** under **Test results**, and it answers a short test prompt. You can also add a model from Hugging Face. Models are large downloads, often several GB, so check the size first. **Model Inventory: Run Local Device Doctor** in the command palette checks Ollama, your GPU and the Gateway.

Without Ollama, everything else works with sample data.

## Where it keeps things

* Your sample data and settings: `~/Library/Preferences/ai.alembra.alembra.plist`
* The Local Model Gateway's log: `~/Library/Logs/Alembra/local-model-gateway.log` (or open **Console** and look under **Log Reports**)
* The Local Model Gateway's own files: `~/Library/Application Support/alembra/local-model-gateway/`. A Hugging Face token, if you add one, goes in your Keychain, never in a file.

To remove Alembra, drag it from Applications to the Trash. To start over with fresh sample data, quit Alembra and run `defaults delete ai.alembra.alembra` in Terminal.

## If it does not open

If macOS still refuses after **Open Anyway**, run the `xattr` command above and open it again. If another program already uses port 4001, the app finds a free port for the Local Model Gateway by itself.

## Feedback

Tell us what you like and what's missing in a [GitHub issue](https://github.com/flywheelms/alembra/issues). The version is in **About Alembra** (the logo at the top left); please include it, your system, and the Local Model Gateway log if something failed.

More about Alembra: [alembra.org](https://alembra.org). Source: [github.com/flywheelms/alembra](https://github.com/flywheelms/alembra) (BSL 1.1).
