# Alembra desktop preview for Windows

Alembra asks several AI models the same question, side by side. Your model summarizes the best elements of their answers, and you refine that Summary with your own knowledge and judgment into refined knowledge, better than any model's answer. Your refinements continually train your own AI model. This is the **UX preview**: the planned interface with sample data, so you can try the design and tell us what you think. It is not ready for daily use yet.

## What you need

* Windows 10 or 11, 64-bit, on Intel or AMD (x64).

## Run it

1. If you have not already, right-click `alembra-windows-x64.zip` and choose **Extract All…**. Opening the zip without extracting it does not work: the app needs all its files beside it.
2. In the extracted folder, open **alembra.exe**.
3. **The first time**, Windows SmartScreen may say "Windows protected your PC", because the preview is not signed yet. Choose **More info**, then **Run anyway**.
4. Windows may ask whether to allow the Local Model Gateway on your network. It only listens on your own computer (127.0.0.1), so you can choose **Cancel** and it still works.

Nothing is installed, and it needs no administrator rights or account.

## Install it (optional)

To keep it, move the whole extracted folder somewhere lasting, such as `%LOCALAPPDATA%\Programs\Alembra`. Then right-click **alembra.exe**, choose **Show more options → Send to → Desktop (create shortcut)**, or pin it to Start.

To update, replace the folder with the new version's. Your data is kept.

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

* Your sample data and settings: `%APPDATA%\ai.alembra\Alembra\`
* The Local Model Gateway's log: `%LOCALAPPDATA%\Alembra\logs\local-model-gateway.log`
* The Local Model Gateway's own files: `%APPDATA%\alembra\local-model-gateway\`. A Hugging Face token, if you add one, goes in Windows Credential Manager, never in a file.

Paste a path like `%APPDATA%\ai.alembra\Alembra` into File Explorer's address bar to open it.

To remove Alembra, delete its folder and any shortcuts. To start over with fresh sample data, delete `%APPDATA%\ai.alembra\Alembra\` too.

## If it does not start

Make sure you extracted the whole zip and are opening `alembra.exe` from the extracted folder. If another program already uses port 4001, the app finds a free port for the Local Model Gateway by itself.

## Feedback

Tell us what you like and what's missing in a [GitHub issue](https://github.com/flywheelms/alembra/issues). The version is in **About Alembra** (the logo at the top left); please include it, your system, and the Local Model Gateway log if something failed.

More about Alembra: [alembra.org](https://alembra.org). Source: [github.com/flywheelms/alembra](https://github.com/flywheelms/alembra) (BSL 1.1).
