# George Ranes — personal website

Plain HTML, CSS and JavaScript. No build step: upload the folder as-is to GitHub Pages or Vercel.

```
index.html                  the whole main site (Home, About, Experience, Mandarin, Contact)
css/style.css               all styling; colors and fonts are set once at the top in :root
js/main.js                  mobile menu, nav highlighting, fade-ins, Mandarin totals
assets/
  resume.pdf                your résumé (replace it to update; keep the filename)
  headshot.jpg              your photo (portrait, about 4:5)
  favicon.svg               the "GR" browser-tab icon
mandarin/
  index.html                the flashcard app
  data/sets.js              your decks: one set per block, one card per line
  data/chars.js             the character dictionary: one character per line
```

## Editing content

Everything you'll change is in `index.html`. Search for `EDIT:` to find the spots meant for you.

- **Add a job.** In the Experience section, copy one `<li class="role"> … </li>` block, paste it where it belongs (newest first), then change the dates, title, organization and bullet points.
- **Photo.** Replace `assets/headshot.jpg` with a new portrait-shaped photo (about 4:5, at least 800 px wide), keeping the filename.
- **At a glance card.** In the About section of `index.html`, each `<dd>` is one row of the card.
- **Résumé.** Replace `assets/resume.pdf` with your PDF, using the same filename. Both résumé buttons point at it.
- **Colors and fonts.** Change them in the `:root` block at the top of `css/style.css`.

## Adding a Mandarin set

1. Open `mandarin/data/sets.js`. Paste a new set before the final `];`, following the same shape as the others:

   ```js
   {
     "id": "restaurant",                   // unique, lowercase, never change it later (progress is saved under it)
     "title": "饭馆 At the Restaurant",
     "subtitle": "Ordering, paying and talking about food.",
     "cards": [
       {"id":1,"hz":"菜单","py":"càidān","en":"menu","cat":"Ordering","toks":[{"c":"菜","p":"cài","t":4},{"c":"单","p":"dān","t":1}]},
       // …one card per line; ids count up from 1 within the set
     ],
     // "cats" is optional. Leave it out and categories are counted from the cards automatically.
   },
   ```

   - `toks` lists each character with its pinyin `p` and tone `t` (1–4, or 5 for neutral), one per Chinese character in `hz`, in order.
   - When two forms are both right, write them in one card with a full-width slash: `"hz":"这儿／这里","py":"zhèr / zhèlǐ"`, and list the `toks` for both forms in order. The slash shows in the pinyin too.
   - Optional card fields: `"kind":"sentence"` for phrases; `"kind":"pattern"` together with a `"pattern":"…"` note shows that note on the back of the card.

2. Run the checker. It lists any character that still needs a dictionary entry, and catches mistakes: a tone mark that doesn't match its tone number, a pinyin line that doesn't match the characters, a duplicate card, or a context note that isn't attached to any card.

   ```bash
   powershell -NoProfile -ExecutionPolicy Bypass -File _tools\check.ps1
   ```

3. For each character it lists, write one line in the `chars.js` format *without* `"sound"` (meanings, words, example sentences) into a scratch file, and add them all at once. The pronunciation notes are generated from the pinyin, using the same wording as every existing entry. Characters already in the dictionary are reused automatically, and every multi-character word in the decks shows up in its characters' Words tab on its own.

   ```bash
   powershell -NoProfile -ExecutionPolicy Bypass -File _tools\add-chars.ps1 -New path\to\new-chars.jsonl
   ```

4. Run the release step, then commit and push. It re-runs the checker and changes nothing if there's a problem; otherwise it stamps fresh `?v=` numbers on the data files (so browsers and the offline app fetch the new data right away) and updates the counts on the main page.

   ```bash
   powershell -NoProfile -ExecutionPolicy Bypass -File _tools\release.ps1
   ```

The `_tools` folder isn't published: GitHub Pages skips folders whose names start with `_`.

Tip: the easiest way to produce a new set is to paste your Quizlet list to Claude and ask for it "in the format of mandarin/data/sets.js and chars.js".

Study progress is saved in each visitor's browser under each set's `id` and each card's `id`, so adding sets or correcting a card never resets anyone's progress. Never rename an existing set's `id` or renumber its cards. Anyone can clear their own progress with **Reset progress** (end of a run, Options, or the deck list).

## Adding context notes

Usage notes for a word live in `mandarin/data/context.js`, keyed by the word exactly as it appears on a card. A card shows a small **context** tag only when it has an entry, in study mode and in the word list:

```js
"吃": {
  "notes": ["One short paragraph per idea."],
  "examples": [{"hz":"你吃饭了吗？","py":"Nǐ chī fàn le ma?","en":"Have you eaten?"}]
},
```

If a word in your notes isn't in any deck yet, add it as a new card at the end of the deck it fits, with the next unused `id`. Notes that apply to several words (like 和 and 跟) are written once at the top of the file and attached to each word. Then run `_tools\release.ps1` as above.

## Previewing locally

Open `index.html` directly in a browser, or run any static server from this folder, for example `npx serve` or VS Code's Live Server.

## Deploying

**GitHub Pages:** create a repository, upload the contents of this folder (so `index.html` is at the top level), then go to Settings → Pages → Deploy from branch → `main` / root. The site appears at `https://<username>.github.io/<repo>/`. Name the repository `<username>.github.io` to serve it from the root.

**Vercel:** click "Add New → Project", import the repository (or drag the folder in), set Framework Preset to "Other" with no build command, and deploy.

A custom domain (e.g. georgeranes.com) can be added in either service's settings.
