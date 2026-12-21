# CombatHighlight

A World of Warcraft addon for WoW Forever.

## What it does

Switches the game's **Self Highlight** when you enter and leave combat. By default it is:

- **In combat:** Outline
- **Out of combat:** Off

## Settings

Click the minimap button, or type `/chl` (or `/combathighlight`), to open the settings window. Drag the minimap button to move it around the minimap. Type `/chl minimap` to hide or show it.

Pick what you want in combat and out of combat from the same eight choices as the game's own Self Highlight setting: Off, Circle, Outline, Icon, or any mix of them.

CombatHighlight replaces the game's Self Highlight setting each time you enter or leave combat, so make your choices in `/chl` instead.

CombatHighlight also has a page in **Options → AddOns**. It shows your choices and has a button that opens the settings window. The choices themselves are not in the game's Options window on purpose: with the controller UI, an addon's settings there (or an addon's dropdown menu) make the game block the controller action bar when the window closes.

### Controller

With the controller UI, the settings window works like the game's Options window: up and down move between the two rows, left and right change the choice, A opens the list (pick with up, down and A), and B closes the list, then the window. To open the window with a button, set one in **Key Bindings → AddOns → CombatHighlight**.

## Install

Copy the `CombatHighlight` folder into your game's `Interface/AddOns/` folder, then type `/reload`.

## Install with WoWDeck (Steam Deck)

In WoWDeck, go to **Get Addons → Manual Install** and paste:

```
MariusNilsenCA/CombatHighlight
```

WoWDeck installs the latest release and finds updates by itself.

## Making a release

1. On GitHub, open **Releases → Draft a new release**.
2. Type a new tag such as `v1.0.1` and click **Create new tag**, then **Publish release**.
3. About a minute later, GitHub Actions attaches `CombatHighlight-v1.0.1-forever.zip` and a `release.json` to the release. WoWDeck needs these two files.
