# Concept images

The images in this folder are early visual inspiration, not screenshots or a specification of the current application. They illustrate possible future IDE directions (screen tree, device-shaped preview, code view, and template browsing).

## Current implementation boundary

The shipped browser scaffold is in `web/`: a small model editor/import-export flow with an approximate HTML/CSS layout and state preview. It has no drag-and-drop design surface, XML/code split, live Android logs, device renderer, template library, or CLI/build backend. The Android project workflow remains the Odin CLI described in the root `README.md`.

The three mockups are retained as design references only:

- `android-scaffold-studio-main-window.png`
- `android-scaffold-studio-code-split.png`
- `android-scaffold-studio-template-library.png`

Future UI work must be tracked in `docs/07-ui-plan.md` and `docs/08-roadmap.md` rather than inferred from these images.
