# MouseHeading

[中文](README.zh-CN.md)

Put on AirPods that support head tracking, look at a display, and hold still for about half a second. The pointer jumps to the center of that display.

<p align="center">
  <img src="docs/demo-en.gif" width="720" alt="Look at the display beside you, hold still for about half a second, and the pointer jumps to its center">
  <br>
  <em>The pointer appears at the center of that display only after your head holds still for about half a second.</em>
  <br>
  <a href="docs/demo.gif">中文</a>
</p>

A menu bar app. Motion sensors in the headphones report which way your head is facing, and the pointer goes to the display you are looking at. The picture and the angles stay on this Mac. It does not open the camera, and it does not use the network.

The idea comes from two apps: [DisplayHop](https://displayhop.com/) sends the pointer to another display with a keyboard shortcut, and [HeadOrbit](https://github.com/Cogria-AI/HeadOrbit) reads head direction from AirPods. This one hops when you turn your head.

## How it hops

1. **Calibrate.** Sit where you usually sit, look at each display in turn, and save the head angle. The front display is the zero. Every other display is saved relative to it.
2. **Look over.** It decides you are looking at a display only after you hold still for about half a second. It does not hop while your head is still turning, or while you are typing, clicking, dragging, or scrolling.
3. **The pointer goes.** It appears at the center of that display's visible area. If it is already on that display, it does not hop again.

## While you use it

- Displays can sit side by side or be stacked. Each display stores the horizontal and vertical angle from when you looked at it.
- Once the pointer is on a display, it leaves only when your head is clearly closer to another one, so it does not jump back and forth between two displays.
- After a hop, it will not hop again for about 0.75 seconds.
- It does not hop while you are typing, clicking, dragging, or scrolling. After you stop, it waits about a second before it hops.
- You can turn off "Move the pointer when you turn" in the menu.
- If you move your chair, or the direction is off after the headphones reconnect, look at the front display and choose "Set zero on the front display". Taking the headphones off and putting them back on keeps the previous zero. The other displays keep the angles saved last time.
- An unplugged display leaves the hop until you plug it back in. Its angle stays saved. The same display keeps that angle even if macOS gives it a new number. A display the app has not seen before shows up in the menu as not calibrated yet.
- The app appears only in the menu bar.

## Requirements

- macOS 14 or later
- The menu can follow the system language, or use Simplified Chinese, Traditional Chinese, or English. With nothing chosen, it follows the system language.
- Headphones that support head tracking, such as AirPods Pro or AirPods Max. They must be connected to this Mac and worn on your head.
- Building from source requires Xcode.

## Install

### Download a release

Download the latest version from [Releases](../../releases). For Apple silicon, choose `MouseHeading-apple-silicon.zip`. For Intel, choose `MouseHeading-intel.zip`. The chip is listed in the Apple menu → About This Mac. Unzip it and drag `MouseHeading.app` into Applications.

This app is not notarized by Apple. The first time you open it, macOS says the developer cannot be verified. **Right-click the app → Open → Open**, or run this once:

```bash
xattr -d com.apple.quarantine /Applications/MouseHeading.app
```

### Build from source

```bash
./run.sh
```

Xcode is required. The script builds the app, signs it for local debugging, and opens `build/MouseHeading.app`. Finder shows the color app icon. Once it is running, the menu bar shows a monochrome icon of AirPods, a display, and a pointer.

### Permissions

- **Motion & Fitness:** The app asks the first time you open it, so it can read head direction. If this is off, go to System Settings → Privacy & Security → Motion & Fitness and turn on MouseHeading.
- **Accessibility:** Required for the pointer to hop. In the menu, click "Allow Accessibility…", then go to System Settings → Privacy & Security → Accessibility and turn on MouseHeading.

## First calibration

<table>
<tr>
<td width="50%" valign="top">
<strong>1.</strong> After the headphones connect, calibration opens on its own if nothing is saved yet. You can also click the menu bar icon and choose "Calibrate displays…".
<br><br>
<img src="docs/calibrate-menu-en.png" width="260" alt="Menu bar: headphones connected. Choose Calibrate displays… to start.">
</td>
<td width="50%" valign="top">
<strong>2.</strong> Sit where you usually sit and look with your head, not only your eyes. If the highlighted display is not the one in front of you, click it first. Look at its center, hold your head still, and press "Save the front display" when the progress finishes.
<br><br>
<img src="docs/calibrate-front-en.png" width="300" alt="Calibration window: the front display is highlighted, the progress is full, and Save the front display is ready.">
</td>
</tr>
<tr>
<td width="50%" valign="top">
<strong>3.</strong> A crosshair appears at the center of each remaining display. Look at the crosshair with your head, in the same direction as that display. It saves on its own after you hold still for about half a second, or you can press the button. The saved angle is the average while you held still. If you saved the wrong one, press "Redo previous", or click a display that is already saved in the diagram.
<br><br>
<img src="docs/calibrate-next-en.png" width="210" align="top" alt="Display 2: look at the crosshair in the center of the highlighted display. It saves when you hold still, or press Save this display.">
<img src="docs/calibrate-crosshair-en.png" width="96" align="top" alt="The crosshair at the center of that display. The blue ring fills while you hold still, or press Save.">
</td>
<td width="50%" valign="top">
<strong>4.</strong> After every display is saved, try it. Look at each display. The matching one lights up in the diagram, and the pointer jumps to its center. Save when it lines up. Allow Accessibility before this try, or the pointer stays where it is.
<br><br>
<img src="docs/calibrate-verify-en.png" width="300" alt="Check the calibration: the matching display lights up. Press Save calibration when it is right.">
</td>
</tr>
</table>

## When it does not line up

**The menu keeps waiting for headphones.** The headphones must be connected to this Mac and worn on your head before there is head data. If they are connected only to a phone, the Mac receives nothing. The model also has to support head tracking.

**The direction is off.** If you turned your chair, or it is off after reconnecting, look at the front display and choose "Set zero on the front display". Taking the headphones off and putting them back on does not require a new zero each time.

**A display was removed, added, or rearranged.** Plugging the same display back in uses the saved angle. If the display is new, or the front display was replaced by a different one, the menu says how many are not calibrated yet. Open "Calibrate displays…" again. Angles that were already deleted cannot be recovered. After the next calibration, they stay.
