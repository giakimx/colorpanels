# Colorpanels prototype

Open **Colorpanels** and choose **Set Colors…** from the color-wheel menu to choose a border color for a window on the current desktop. The list updates as windows open and close. Enable Accessibility to improve window titles and Mission Control thumbnail matching. Swipe up or press **Control–↑** to see the borders.

Color choices and **Off** are saved locally. With one window open for an app, the choice becomes that app's default. With multiple distinctly titled windows, a choice is remembered for that app and title. Windows with indistinguishable titles use the app default.

This is a local, ad-hoc signed prototype for macOS 26 or later.

## Build from source

Run `./build.sh` with the Xcode command-line tools. It builds for the current Mac's architecture, verifies the app signature, and produces an app bundle and ZIP under `build/`.
