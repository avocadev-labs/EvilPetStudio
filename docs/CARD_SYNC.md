# CLOUDY.WAV — EVIL PET SD card sync

Two-way sync between a local mirror folder on the Mac and the EVIL PET's microSD card.
Core: `Sources/EvilPetCore/Sync/`. App: `Sources/EvilPetStudio/Sync/`. Entry point: the **SYNC**
button in the Sample Browser header.

## Card facts this is built on (researched 2026-10-29)

- File system FAT32 (manual's recommendation; FAT16 and exFAT also work). The user's card is
  exFAT, 64 GB, volume `EVILPET`. The local copy is `~/Music/Music Production/Hardware/Evil Pet/Evil Pet Presets Backup CARD`:
  flat, 123 `.EVL` and 86 `.WAV`.
- A preset is `NAME.EVL` (JSON). Its `file` key is a **bare WAV name in the preset's own folder**.
  On save, the PET writes the WAV under the same name next to the preset, and it writes
  `NAME.EVL.bak` when it overwrites a preset.
- Live-input presets (line, mic, radio) carry a self-named `file` key that has no WAV. That's
  normal (37 such presets on the user's card). These are never "fixed" or flagged.
- Folders are allowed (shown with ≡ on the PET). Program Change selects by file index within the
  current folder (first 127 only), so adding or renaming files can shift PC numbers.
- Deleting a preset on the PET does not delete its WAV, and the reverse is also true.
- The root can hold a firmware `evilpetXXXX.fw`. macOS adds `._*` AppleDouble sidecars and
  `.fseventsd`, and the PET lists `._` files, so they must never land on the card.

## What is synced

Folders, `.wav` and `.evl`, nothing else. Ignored on both sides: dot files (`._*`, `.fseventsd`,
`.DS_Store`), `.EVL.bak`, `.fw`, and every other extension. `.evl` files are copied byte for byte
and **their contents are never edited**.

## How changes are detected

`SyncScanner` takes size and modification date by stat. A file whose size and date still match its
baseline record reuses the recorded SHA-256. Every other file is hashed, so a second preview
of a 129 MB card takes about 0.01 s. Paths compare case-insensitively after Unicode NFC
normalization, like FAT, exFAT and default APFS.

The baseline (`~/Library/Application Support/EVIL PET Studio/CardSync/<volumeUUID>_<mirror>.json`)
is what both sides agreed on at the last successful sync. There is one per card and mirror
folder, so pointing at a new mirror starts again from a first sync.

| Mac vs baseline | Card vs baseline | Plan |
|---|---|---|
| changed | unchanged | carry to card (copy / replace / delete) |
| unchanged | changed | carry to Mac |
| same change | same change | nothing |
| different changes | different changes | **conflict**, skipped until the user picks a version |
| file gone, same hash appears elsewhere | original untouched | **rename** on the other side |

On the first sync (no baseline) nothing counts as deleted: files on one side are copied,
identical files are adopted, and files that differ are conflicts. An item that's still unresolved
keeps its old record, so the same proposal comes back next time instead of being forgotten.

## Safety rules

- **Preview Changes writes nothing.** Card insertion triggers a preview only. Auto-copying *new*
  files on insertion is an opt-in setting and is off by default.
- Replace, rename, delete and folder deletion each need a ticked checkbox. Conflicts default to Skip.
- Before every action the applier checks that the card is still available, and that the source
  and target files still match the preview's size and date. If either changed, the action is skipped,
  never overwritten.
- Before a replace or delete, the old file is copied to
  `Hardware/Evil Pet/CLOUDY.WAV Backups/<timestamp>/{card,mac}/<path>` and verified by hash. Each
  run writes `journal.json` there.
- Replace writes the new file under a hidden name, verifies its hash, moves the original aside,
  renames the new file in, and only then deletes the original. Any failure restores the original.
- Card writes go through `CardFileService`: staged, no overwrite, and `._` sidecars removed.
  A folder is deleted only when it's empty apart from macOS bookkeeping.
- `CardEjectGuard` refuses unmount requests (Finder, EJECT, `diskutil`) while syncing (verified
  on a FAT32 image). A forced eject or a pulled card stops the run after the current file.
- Reference warnings appear when a WAV that a preset uses would be deleted or renamed (the preset
  keeps the old name, because contents are never edited), or when a preset is copied without its WAV.

## Testing

`Tests/EvilPetCoreTests/SyncPlannerTests.swift` covers the rules in memory, and
`SyncEngineTests.swift` covers scanning, applying, backups and refusals in temporary folders.
An integration run used a copy of the real local library and a FAT32 image
(`hdiutil create -size 300m -fs "MS-DOS FAT32" -volname X -layout MBRSPUD x.dmg`). The first sync
copied 209 files (byte-identical, 0 sidecars). A second round of two-way edits produced the right
rename, replace, delete, copy, folder and conflict actions with backups. **Not yet run against the
real card.**
