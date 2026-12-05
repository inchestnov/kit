# Kit: macOS smoke test

1. Run `make install`; check that the icon appears in the menu bar and that there is no Dock icon. Grant Accessibility access to test pasting.
2. In TextEdit, copy 11 different plain-text strings in sequence, waiting about a second between copies. Press ⌥ Space: the panel should open in the center of the display containing the pointer and show the 10 most recent entries with their dates and times. Check light and dark appearance, multiline text, arrow keys, and Esc.
3. In TextEdit, place the cursor somewhere new, open the panel, select an older entry, and press Enter. The full text should be pasted into TextEdit; the history should remain unchanged. Copy the same text manually: the entry should move to the top without creating a duplicate.
4. Restart Kit, then run `make install` again: check that history is preserved, the app restarts, pasting still works, and the Launch at Login setting is retained. To test launch at login, log out and back in.
5. If a password manager is available, use test data only: its concealed clipboard entry should not appear in history. A password that the source app does not mark as sensitive may go undetected; the filter is not a guarantee.
6. Observe Kit in Activity Monitor for a minute without copying anything and with the panel closed. Resource usage measurements depend on the system.

## Pinning, search, and JSON

Use disposable TextEdit documents and test data only.

1. Copy `{"z":123456789012345678901234567890,"a":[true,null],"s":"a  b"}`.
   Open with ⌥ Space. Type `1234567890`; use ←/→ within search and verify
   that the cursor moves without opening actions. Press ↓, type more text, and confirm search still receives it. Press ⌥ Enter: the
   menu opens next to the selected row. ↑/↓ selects an action.
2. Select Pin and press Enter. The panel stays open, nothing is pasted,
   and the same clip is selected under Pinned. Clear search and copy more
   than 10 other strings; verify Pinned remains and Recent holds 10.
   Restart Kit and verify the pin survives. Unpin the oldest clip: its
   original date stays, the clip remains in Recent, and the oldest other
   recent clip is evicted. Pin and unpin must not change the clipboard.
3. Find the JSON clip again. ⌥ Enter, then ↓ Enter opens a two-space JSON preview.
   Check key order, the large integer, and string whitespace. Esc returns
   to the same row with search focused. Open actions then Esc: the same row remains selected.
   Repeat both returns using ← instead of Esc; the same clip should remain
   selected. In search, ← should still move the text cursor.
   Enter now pastes the original one-line text in TextEdit.
4. Reopen, select Format as JSON…, then Enter in the preview: TextEdit
   receives formatted text. Reopen history: there is no new formatted clip
   and the original clip is unchanged. Check multiline scrolling in the
   preview and menu placement near the first and last visible rows.
5. Copy `{"a":1,}`. Open its JSON action: a short error appears, Kit stays
   focused, and the clipboard and original clip remain unchanged. Esc
   closes the panel; normal Enter on the clip still pastes its original.
6. Search for text absent from both sections: check the empty state, then
   clear search. Check all of the above in light and dark appearance.

## Search focus

Open with ⌥ Space and type without clicking. Use ↓ and ↑ repeatedly, then type
more text: the caret remains in search, the first arrow moves the selection, and
new text filters the list. Check ←/→ cursor movement, Shift selection, ⌘ A/C/V,
non-Latin input and input method candidates. Return from Pin or JSON actions
and verify typing searches immediately. Test reopening after Esc and clicking
Clear search. Opening actions with ⌥ Enter must still support ↑/↓ and Enter.
