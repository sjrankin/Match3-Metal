# Match3-Metal
Stuart Rankin\
December 2026

## Summary
Port of [BoardTestG](https://github.com/sjrankin/BoardTestG) from Godot implementation to Swift/Metal implementation. This restricts the platforms for Match3-Metal to macOS and iOS (and iPadOS) but allows for more specific platform integration (eg, better use of existing functionality rather than on a more general-purpose model).

Claude was used to port BoardTestG to Swift/Metal. The initial test of Match3-Metal is intended to be a visual and functional clone of BoardTestG. There are some minor differences but they are mostly unnoticeable.

A quick survey of Match3-Metal shows lighting and shadows look subjectively better. 3D physics were a little worse and needed specific prompts to Claude to address. (Which involved performance tuning as well when some fixes resulted in lower frame rates.)

## Video Samples

### Cube
The "3" in Match3 doesn't only refer to how many related blocks must be side-by-side to be removed, but a 3D game mode as well. This video shows Match3-Metal running with a cube as a game board. (It also shows off one of the "malicious" modes that makes it harder for the user to provide challenges - a spot light is orbited around the board, periodically obscuring the colors.)

https://github.com/user-attachments/assets/79a36765-7aeb-4108-882c-e5c8fe1fac69

### 2D Board + Sphere Shapes

Among the several shapes available to create pieces is a sphere. 

https://github.com/user-attachments/assets/cbde7c7c-4059-49b7-8fb1-8024aca37b96

The lighting in the pulsing, blue sphere is the same as in BoardTestG - an immovable and unplayable piece.

### 2D with Joined Cubes

Match3-Metal supports multiple shapes, including joined shapes. This video shows joined cubes.

https://github.com/user-attachments/assets/6cc50f16-da85-4679-ba53-022940396968

### Touring

The game supports a tour when it is playing in demo mode.


https://github.com/user-attachments/assets/0b5fb5b6-9d69-40d4-a2bc-e08fa63dd0fe




