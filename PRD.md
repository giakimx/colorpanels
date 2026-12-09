# Colorpanel product requirements

**Status** · Draft for prototype development

**Date** · December 8, 2026

## Problem and goal

When several macOS windows look alike, Mission Control makes them visible but can still leave users reading titles or opening the wrong window. Colorpanel lets users give an individual window a color so they can find it at a glance with the Mission Control gesture they already use.

The initial audience is Mac users who keep several similar windows open, including multiple windows from the same app. For example, someone could mark a browser window for production work amber and a second browser window for a test environment cyan.

## First prototype

Build a small native utility that draws a click-through overlay over the real Mission Control view. Start on one test Mac, one display, and one Space. Provide a minimal way to tag two open windows from the same app with different colors. Use the prototype build for validation so testers can use their own windows and normal Mission Control gesture.

The implementation hypothesis is to observe Mission Control through macOS Accessibility, associate each tagged window with its thumbnail, and draw an aligned border in a transparent overlay. The Mission Plus project documents a similar technique for placing controls over previews. Mission Control's accessibility structure and thumbnail positioning need verification on the target macOS build. [Mission Plus implementation](https://github.com/j1mmy2hang/mission-plus)

### Prototype acceptance

- Tag two similar windows in the same app. Open Mission Control with a trackpad gesture or the system shortcut. Each color appears around its intended thumbnail by the time the overview settles.
- Open or close a third window to force a layout change, then reopen Mission Control. The borders follow the tagged windows to their new positions. Repeated entry and exit leaves the desktop clear.
- Select each tagged window using the native preview. The overlay passes through clicks and leaves native selection, keyboard navigation, and gestures usable.
- Close a tagged window and open another with the same title. The new window starts untagged. If a thumbnail cannot be matched confidently, omit its border.
- Confirm that the glow is easy to identify on both light and dark previews and remains visually distinct from the system's selection indicator.

Advance the overlay to MVP if those checks pass repeatably on the test configuration. If window matching or border placement remains unreliable, evaluate a Colorpanel-owned window picker before expanding the overlay.

## MVP experience

1. Download Colorpanel from its website, drag it to Applications, and open it.
2. Follow first-launch guidance to grant Accessibility access in System Settings. Colorpanel explains that it uses access to identify windows and align the overlay, and checks again when the user returns.
3. Assign, change, or clear a color on the active window using a menu bar palette. Capture the active window before the palette opens so the command applies to the window the user was working in. Give each color a text name and make the palette keyboard-operable.
4. Open Mission Control as usual and choose the window by its border. Colors stay associated with open windows while Colorpanel is running, even if a title changes. Closing the window ends the association.
5. Pause the overlay or quit from the menu bar. If access is denied or revoked, clear the overlay and show how to restore access.

MVP scope covers individual macOS windows. Browser tabs inside a single window, tags restored after app or Mac relaunch, and custom palettes are deferred. Publish tested macOS versions and hardware support with the release. Test multiple Spaces, displays, display scaling, fullscreen windows, and grouped previews before advertising support for those configurations.

## Border and glow

Use the mockup's amber, cyan, and magenta as the starting palette. Trace the thumbnail's rounded contour with a thin, crisp colored stroke and a soft, low-opacity halo that fades outward. Keep the glow static and the window content clear. Untagged previews retain the system appearance.

Start with an approximately 2-point stroke and a 6–10-point outward glow. Tune both on the test Mac so the edge reads at a glance against light and dark backgrounds and the halo stays close to its window when previews sit next to one another. Preserve the native focus indicator and the Spaces strip. Use a sanitized mockup or staged windows for public screenshots.

## Open-source release and installation

- Publish the source under the owner's personal GitHub account with a license, build instructions, supported configurations, and a way to report issues. MIT is the proposed license. Confirm the license and review any third-party code before publishing.
- Publish a Developer ID–signed and notarized drag-to-Applications DMG as a versioned GitHub Release. Staple the notarization ticket and verify the downloaded DMG on a clean Mac with default security settings.
- Give the website one primary **Download for Mac** button linking directly to the stable DMG. Show supported macOS versions and three installation steps: open the DMG, drag Colorpanel to Applications, and launch Colorpanel to grant access. Include a secondary link to the source.
- Keep tagging local. The overlay design uses Accessibility and draws around existing previews. Screen capture, accounts, and analytics are outside the MVP scope.

## Success and release checks

- **Recognition.** In a small usability test, ask participants to find a target among similar windows with and without tags. Record time to correct selection, wrong-window selections, and whether the glow looks distracting. Look for quicker correct selections without more mistakes.
- **Setup.** Ask a nontechnical tester to start from the website and reach their first tagged window without assistance. Record where they hesitate or get stuck, especially at the Accessibility prompt.
- **Reliability.** Verify startup, tag changes, permission revocation, repeated Mission Control entry and exit, and app quit on each advertised configuration. An incorrect or orphaned border blocks release.
- **Distribution.** Confirm the landing-page button serves the intended signed release and a clean Mac can install and launch it without a Terminal command or security override. Confirm the source builds using the published instructions.
