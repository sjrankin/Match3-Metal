# Match3-Metal
Stuart Rankin\
December 2026

## Summary
Port of [BoardTestG](https://github.com/sjrankin/BoardTestG) from Godot implementation to Swift/Metal implementation. This restricts the platforms for Match3-Metal to macOS and iOS (and iPadOS) but allows for more specific platform integration (eg, better use of existing functionality rather than on a more general-purpose model).

Claude was used to port BoardTestG to Swift/Metal. The initial test of Match3-Metal is intended to be a visual and functional clone of BoardTestG. There are some minor differences but they are mostly unnoticeable.

A quick survey of Match3-Metal shows lighting and shadows look subjectively better. 3D physics were a little worse and needed specific prompts to Claude to address. (Which involved performance tuning as well when some fixes resulted in lower frame rates.)
