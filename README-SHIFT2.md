# MiddleDrag Shift2

This fork provides smooth trackpad orbiting in Autodesk Fusion without taking over
macOS three-finger gestures:

- `Shift + two fingers` generates a regular `Shift + middle-drag`.
- Moving two fingers without Shift generates a smooth middle-drag for panning.
- Pinching or spreading two fingers generates a high-frequency smooth wheel stream
  for zooming.
- While a custom gesture is active, Fusion's duplicate low-rate native scroll or
  magnify stream is suppressed. This keeps focused and unfocused windows on the
  same input path.
- Three-finger gestures are not intercepted, so macOS Space switching continues to work.
- Custom two-finger pan and zoom start when the pointer is over a Fusion window,
  even if that window is not currently focused.
- The app is a standalone replacement for the original MiddleDrag, with its own name
  and bundle identifier.
- The setup flow that changes macOS three-finger gesture settings and the original
  app's automatic updater have been removed.

## Installation

1. Quit the original MiddleDrag so that two gesture handlers do not run at the same
   time.
2. Move `MiddleDragShift2.app` to `/Applications`.
3. On first launch, right-click the app and choose **Open**.
4. Allow the app in **System Settings → Privacy & Security → Accessibility**.
5. Make sure **Enabled** is checked in the MiddleDrag Shift2 menu. The bundled
   defaults already provide the Fusion navigation mapping; no gesture remapping is
   required.

After verifying the replacement, you can remove the original `MiddleDrag.app`, revoke
its **Accessibility** permission, and remove it from **General → Login Items**.
MiddleDrag Shift2 does not depend on the original app.

## Fusion settings

No Fusion preference changes are required. Leave the standard **Fusion** mouse setup
and **Use gesture-based view navigation** at their defaults. MiddleDrag Shift2
replaces only the low-rate trackpad motion while a recognized gesture is active and
sends the same middle-button and wheel inputs that the default Fusion navigation
scheme already understands.

Navigation:

- Move two fingers to pan.
- Pinch or spread two fingers to zoom.
- Hold Shift and move two fingers to orbit.

The existing Fusion **Reverse zoom direction** preference is respected.

## Building locally

Requirements: macOS 15 or later and Apple Command Line Tools.

```bash
./build-local.sh
```

The app is written to `dist/MiddleDragShift2.app`.
