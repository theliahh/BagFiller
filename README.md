# BagFiller

A World of Warcraft retail addon that quickly splits a stack of an item to fill up empty bag space.

## Usage

- `/bagfiller` or `/bf` — toggle the BagFiller window.
- The window lists every stackable item currently in your bags, grouped by item, with the total count you're carrying.
- Click an item to select it.
- Click **Fill Bag** to split your largest stack of that item evenly across every empty bag slot (1 is always kept behind in the source stack so it isn't drained to empty).
- The "Empty slots" counter at the top of the window shows how much free bag space you currently have, and updates automatically as your bags change.

## Requirements

- WoW retail, interface version 120100 (patch 12.1).

## Notes

- Only scans your regular bags (backpack + 4 bag slots), not the bank or reagent bag.
- Items with a max stack size of 1 (non-stackable items) won't appear in the list.
