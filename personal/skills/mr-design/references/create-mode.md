# Create mode

Use when there is no existing mockup, or the existing one is thrown away.

Before inventory, write a working brief from the supplied material:

- Who uses the screen, and in what situation?
- What is the primary task or decision, and what does success look like?
- What are realistic minimum, typical and maximum content ranges?
- Which empty, loading, error, overflow and permission states matter?

State the likely reading and ask only about material gaps. Use the brief for inventory and verify.

1. **Brief to inventory.** List every screen region and control the mockup needs. For each, name the CUI component with the decision matrix and note it in a working map: `need -> component -> snippet file`.
2. **Kit check.** Open `manifest.json`. Confirm each component, variant and state exists. Anything missing is an uncaptured state or a custom element; decide now.
3. **Shell.** Start from the page-surface snippet or class and the theme switch. Include the kit CSS inline (or relative `<link>` when the kit ships beside the file). Add the pin meta tag.
4. **Compose.** Paste snippets in order. Pick the state the viewer should see (an open select popup, a selected segment, a sorted table, an error field). Layout wrappers use your own classes with `--cui-*` spacing, radius and surface tokens.
   Group related items by proximity before adding a container. Alternate tight group spacing
   with generous separation using `--cui-*` spacing tokens. Keep density suited to a task-focused
   product screen. CUI surfaces are tinted by elevation, so most look like cards and a surface
   nested inside another is normal; judge grouping and hierarchy, not container count.
   For new regions, avoid these patterns unless the brief or supplied design asks for them:
   - Identical icon + heading + text tiles as page structure when the content is not equivalent.
   - A hand-built hero number with a small label and a row of supporting statistics; the `stat-card` snippet is allowed.
   - An eyebrow: a small category label stacked above a heading that already names the section.
   - A modal for a task needing neither interruption nor protected focus.
5. **Interaction.** If the brief wants clickable behaviour, add minimal JS that toggles snippet states by swapping to the matching snippet DOM, not by adding styles. Mark simulated actions in the UI text or a note.
   For copy added to the mockup, controls name their action, errors name the problem and
   recovery, and empty states say what belongs there and how to add it. Label invented figures
   and records as illustrative in the UI or notes. Supplied copy stays intact under `SKILL.md` rule 6.
6. **Verify.** Render at desktop and narrow widths in light and dark. Compare each component with its `gallery.html` entry. Exercise every interactive component in its visible states (popups, disabled, focus by keyboard, empty, loading, error). A closed trigger does not prove its popup matches.
   Render the longest realistic content, an empty state and many items, such as table rows or
   chips; confirm that nothing overflows, overlaps or clips. Blur the rendered detail and
   confirm the primary element and major groups remain identifiable in order.
7. **Report.** Run `coverage` on the result, then fill the hand-off in [done and escalation](done-and-escalation.md).

Theme: set `data-cui-theme="light"` or `"dark"` on the root element. A theme toggle is allowed; it only changes that attribute (and `color-scheme`).
