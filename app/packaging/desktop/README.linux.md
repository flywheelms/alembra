# Alembra desktop preview for Linux

Alembra asks several AI models the same question, side by side. Your model summarizes the best elements of their answers, and you refine that Summary with your own knowledge and judgment into refined knowledge, better than any model's answer. Your refinements continually train your own AI model. This is the **UX preview**: the planned interface with sample data, so you can try the design and tell us what you think. It is not ready for daily use yet.

## What you need

* 64-bit Intel or AMD (x86-64).
* Ubuntu 24.04 or a similar recent distribution with GTK 3 and libsecret (any desktop that runs GNOME or GTK apps has them). On a minimal system: `sudo apt install libgtk-3-0 libsecret-1-0`.

## Run it

This folder is the whole app. If you have not unpacked it yet:

```sh
mkdir alembra
tar -xzf alembra-linux-x64.tar.gz -C alembra
```

Then open it from a terminal:

```sh
./alembra/alembra
```

Nothing is installed, and it needs no administrator rights or account. Keep the files together: `alembra` needs the `lib` and `data` folders beside it. `alembra.png` is the app's icon, for your app menu.

## Install it (optional)

To keep it and open it from your desktop's app menu:

```sh
mkdir -p ~/.local/opt ~/.local/share/applications
mv alembra ~/.local/opt/alembra
cat > ~/.local/share/applications/alembra.desktop <<DESKTOP
[Desktop Entry]
Type=Application
Name=Alembra
Comment=The Knowledge Development Environment
Exec=$HOME/.local/opt/alembra/alembra
Icon=$HOME/.local/opt/alembra/alembra.png
Categories=Development;Utility;
DESKTOP
```

To update, replace `~/.local/opt/alembra` with the new version's folder. Your data is kept.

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

* Your sample data and settings: `~/.local/share/ai.alembra.alembra/`
* The Local Model Gateway's log: `~/.local/state/alembra/local-model-gateway.log`
* The Local Model Gateway's own files: `~/.config/alembra/local-model-gateway/`. A Hugging Face token, if you add one, goes in your system's keyring, never in a file.

To remove Alembra, delete its folder (and `~/.local/share/applications/alembra.desktop` if you installed it). To start over with fresh sample data, delete `~/.local/share/ai.alembra.alembra/` too.

## If it does not start

Run it from a terminal to see why. An error about `libgtk-3.so.0` means GTK 3 is missing (see **What you need**). If another program already uses port 4001, the app finds a free port for the Local Model Gateway by itself.

## Feedback

Tell us what you like and what's missing in a [GitHub issue](https://github.com/flywheelms/alembra/issues). The version is in **About Alembra** (the logo at the top left); please include it, your system, and the Local Model Gateway log if something failed.

More about Alembra: [alembra.org](https://alembra.org). Source: [github.com/flywheelms/alembra](https://github.com/flywheelms/alembra) (BSL 1.1).
