# Third-party code

Rooibos is under the GNU General Public License version 3 (`LICENSE`). It started as part of Muta, a personal fork
of [Boring Notch](https://github.com/TheBoredTeam/boring.notch) (GPL-3.0), and includes code from these projects.

## Settings: Boring Notch

`Sources/Rooibos/App/Settings.swift` adapts Boring Notch's `SettingsView.swift` and
`SettingsWindowController.swift` (https://github.com/TheBoredTeam/boring.notch, GPL-3.0, © The Bored Team
and contributors): the window, its sidebar, and the grouped form and About page layouts.

## Corners: Fillet

`Sources/Rooibos/Corners/CornerShape.swift` and `Sources/Rooibos/Corners/Corners.swift` come from
[Fillet](https://github.com/QuantIntellect/fillet) 1.0.1. `CornerShape` builds on
[figma-squircle](https://github.com/phamfoo/figma-squircle) (MIT, © 2021 Tien Pham).

```
MIT License

Copyright (c) 2026 QuantIntellect

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

-------------------------------------------------------------------------------

The corner-smoothing geometry in Sources/Fillet/CornerShape.swift follows the
construction in figma-squircle (https://github.com/phamfoo/figma-squircle):

MIT License

Copyright (c) 2021 Tien Pham

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## Menu bar: Thaw

`Sources/Rooibos/MenuBar/MenuBar.swift` follows Thaw's `MenuBarOverlayPanel` (its window level and full-screen
handling), and `MenuBarLayout.swift` started from Thaw's `MenuBarShapePathBuilder`, from
[Thaw](https://github.com/thaw-app/Thaw) 3, Copyright (c) 2026 Toni Förster, under the GNU General Public License
version 3. No code from Thaw's closed PlatformRuntimeKit is used, so Thaw's licence exception for it doesn't apply.

## Windows: Loop

`Sources/Rooibos/Windows/Loop/` is Loop's window engine (the window model, the frame resolver, the action engine,
the resize animation, window records, padding, screen order, the SkyLight helpers and the geometry, screen and
Accessibility extensions they use), from [Loop](https://github.com/MrKai77/Loop), Copyright (c) Kai Azim and
contributors, under the GNU General Public License version 3. Each file's header says it's from Loop; changes are
marked `// Rooibos:` (no stashing, no Luminare, a renamed `screenWithMouse`, an SF Symbol in place of an image,
Reduce motion respected, glides on their own thread). `LoopLog.swift` stands in for Scribe, and `LoopDefaults.swift`
holds the settings the engine reads. `Sources/Rooibos/Windows/WindowShortcuts.swift` is Rooibos's own: its
shortcuts, plus Loop's `actionAfterScreenSwitch`.
