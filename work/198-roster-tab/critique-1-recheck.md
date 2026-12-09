## **PASS**

1. **Raid picker selection and keyboard close — resolved.**  
   `design/198-roster-tab/versions/{a,b,c}.html`, `rtPicker()` now uses focusable `<button>` options for both raids, with `data-goto="pick-other"` on Onyxia’s Lair. The Escape handler closes an open picker and returns focus to its dropdown. `brief.md` records offline proof for all three versions: selecting Onyxia reaches `pick-other`, reopening reaches `pick-other-open`, and Escape returns to `pick-other`. This satisfies round-1 fix 1 and checklist 5.

2. **Version C stand-by viewport — resolved.**  
   `design/198-roster-tab/versions/c.html` puts the state legend in `.rt-sbhead` and reserves `.rt-c .rt-strip { min-height: 60px; }`. The refreshed full and crowded captures show the stand-by heading, legend, and multiple complete stand-by rows above the footer at both widths; content is no longer hidden behind it. This satisfies round-1 fix 2 and checklist 3–4.

| Version | State | Theme | Width | Inspected image | Result |
|---|---|---:|---:|---|---|
| C | full | default | 390 | `c-full-default-390.png` | Pass — visible stand-by rows and scroll area |
| C | full | default | 1440 | `c-full-default-1440.png` | Pass — complete heading/legend and usable stand-by viewport |
| C | crowded | default | 390 | `c-crowded-default-390.png` | Pass — maximum content retains visible stand-by rows |
| C | crowded | default | 1440 | `c-crowded-default-1440.png` | Pass — 12-person stand-by area is visibly scrollable and unobscured |

The compact C layout remains an acceptable trade-off: it preserves its 40-person roster scan while giving stand-by a bounded scroll region. I did not select an alternative for Robert.

**Model:** `gpt-5.6-terra`.  
**Evidence limit:** fixes-only re-check. I inspected only the two original findings, their refreshed source/proof, and the four supplied refreshed C captures; I did not re-audit unrelated states or claim unrecorded runtime behavior. Approval still requires Robert’s “merge.”
Unchanged: /git/bureaucracy-forever-addon is as the command found it.
