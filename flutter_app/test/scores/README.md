# Test scores

Real MusicXML files, committed so the tab converter is tested on material it did not invent.

| File | Piece | Source | Licence |
| --- | --- | --- | --- |
| `schubert_das_wandern.musicxml` | Schubert, *Die schöne Müllerin* D.795 no. 1, "Das Wandern" | [OpenScore Lieder](https://github.com/OpenScore/Lieder), `scores/Schubert,_Franz/Die_schöne_Müllerin,_D.795/01_Das_Wandern/lc5004731.mxl`, extracted from the `.mxl` container | **CC0 1.0** (the repository licence; the music itself is public domain) |
| `schubert_ungeduld.musicxml` | Schubert, *Die schöne Müllerin* D.795 no. 7, "Ungeduld" | same repository, `07_Ungeduld/lc4985951.mxl` | **CC0 1.0** |

Both are piano-vocal scores, so they exercise the part that is hardest for a guitar: notes outside the
instrument's range. The converter reports those as unplaced instead of moving them silently, which is
what the tests assert.

Not committed, used locally only: pieces from guitarnotation.com. Their MusicXML carries the notice
"Melody in the public domain. Arrangement © 2026 guitarnotation.com, free to download, print and play
for your own practice" — free for practice, not redistributable, so they cannot live in this repository.
They were useful for a correctness check against a published ASCII tab and nothing more.
