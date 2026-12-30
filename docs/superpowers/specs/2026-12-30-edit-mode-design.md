# Edit mode, and launcher apps in Settings

Status: approved 2026-12-30.

**Why.** The bar is for using, not editing: no launcher edits on it, and no moving a widget by accident.

**Approaches.** Settings only (least work, but you arrange the bar without touching it), or Settings plus an edit mode (real tiles can still be dragged, on purpose). Picked: Settings plus edit mode.

**Design**
- Launcher tile: no + and no card; icons only open things. Dropping an app on it does nothing. When empty it shows "Add apps", which opens Settings.
- Settings > Widgets: each Launcher row has "Edit apps…", opening the existing editor (add, remove, reorder, web links). The launcher's right-click menu has it too.
- Moving widgets on the bar (drag, Move back, Move forward, the VoiceOver moves) works only in edit mode, entered with right-click > Edit bar.
- Edit mode: dashed outline on tiles, a Done button at the end of the bar, clicks on tiles open nothing, the bar does not slide away. Not saved: it ends when Mensola quits.

**Unchanged.** Reordering rows in Settings; Size and Remove from bar in the right-click menu; dropping files on the File tray.

**Also.** Update the landing page lines that describe the old behaviour, without deploying.

**Not included.** Pinning or hiding apps in Most used.

**Added the same day, on request: icons for web links.** In the launcher editor each web link has a button to choose a picture, and one to go back to the letter. The picture is copied into `icons` in Mensola's data folder at 256 px, so the original can be moved. Nothing is fetched from the website.
