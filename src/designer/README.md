# Designer package status

Reserved for future screen-tree/property editing and model mutation helpers. No designer engine is implemented here. The basic browser prototype currently lives in `web/`; it is intentionally not a source of truth or a round-trip editor.

Keep design operations on the shared `parser.AppModel`, validate before generation, and preserve user-owned project logic. See `docs/07-ui-plan.md`.
