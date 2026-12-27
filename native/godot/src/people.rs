//! People in Godot: the captured movements, and the one who moves a skeleton by them.
use std::cell::RefCell;
use std::collections::HashMap;
use std::sync::Arc;

use embrume_motion::library::{Build, Library};
use embrume_motion::matching::Index;
use embrume_motion::mover::{Grasp, Hold, Mover, Wield, Wish};
use glam::{Quat, Vec2, Vec3};
use godot::classes::{FileAccess, Skeleton3D};
use godot::prelude::*;

fn vector(v: Vector3) -> Vec3 {
    Vec3::new(v.x, v.y, v.z)
}

fn back(v: Vec3) -> Vector3 {
    Vector3::new(v.x, v.y, v.z)
}

fn turn(q: Quat) -> Quaternion {
    Quaternion::new(q.x, q.y, q.z, q.w)
}

/// The movements that all people share.
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct Movements {
    held: Option<(Arc<Library>, Arc<Index>)>,
}

#[godot_api]
impl Movements {
    /// Reads the file made by `tools/gait.py`; false when it cannot.
    #[func]
    fn read(&mut self, path: GString) -> bool {
        match Library::read(FileAccess::get_file_as_bytes(&path).as_slice()) {
            Ok(library) => {
                let index = Index::new(&library);
                self.held = Some((Arc::new(library), Arc::new(index)));
                true
            }
            Err(e) => {
                godot_error!("{path}: {e}");
                false
            }
        }
    }

    #[func]
    fn names(&self) -> PackedStringArray {
        self.held.iter().flat_map(|(l, _)| l.clips.iter().map(|c| GString::from(&c.name))).collect()
    }

    #[func]
    fn seconds(&self, name: GString) -> f32 {
        self.held.as_ref().and_then(|(l, _)| l.clip(&name.to_string()).map(|c| l.seconds(c))).unwrap_or(0.0)
    }

    /// One who moves a skeleton whose bones bear the names of the library.
    #[func]
    fn mover(&self, skeleton: Gd<Skeleton3D>) -> Option<Gd<PersonMover>> {
        let (library, index) = self.held.as_ref()?;
        let mut rest = HashMap::new();
        for k in 0..skeleton.get_bone_count() {
            rest.insert(skeleton.get_bone_name(k).to_string(), vector(skeleton.get_bone_global_rest(k).origin));
        }
        let build = Build::new(library, &rest).map_err(|e| godot_error!("{e}")).ok()?;
        let bones = library.bones.iter().map(|b| skeleton.find_bone(b)).collect();
        let mover = Mover::new(library.clone(), index.clone(), build);
        Some(Gd::from_object(PersonMover { mover, library: library.clone(), bones, skeleton }))
    }
}

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct PersonMover {
    mover: Mover,
    library: Arc<Library>,
    bones: Vec<i32>,
    skeleton: Gd<Skeleton3D>,
}

#[godot_api]
impl PersonMover {
    /// Goes on by a frame. `at` and `heading` are those of the root, whose front is +Z;
    /// `ground` takes a place and returns the direction of the ground there, with its height as w.
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn advance(&mut self, dt: f32, at: Vector3, heading: f32, velocity: Vector3, wanted: Vector3, facing: f32, airborne: bool, wade: f32, gaze: Vector2, ground: Callable) {
        let wish = Wish {
            at: vector(at),
            heading,
            velocity: vector(velocity),
            wanted: vector(wanted),
            facing,
            airborne,
            wade,
            gaze: Vec2::new(gaze.x, gaze.y),
        };
        let flat = !ground.is_valid();
        let asked = RefCell::new(0_u32);
        let below = |p: Vec3| {
            *asked.borrow_mut() += 1;
            if flat {
                return (at.y, Vec3::Y);
            }
            let g: Vector4 = ground.call(&[back(p).to_variant()]).to();
            (g.w, Vec3::new(g.x, g.y, g.z))
        };
        self.mover.advance(&wish, &below, dt);
        for (k, bone) in self.bones.iter().enumerate() {
            self.skeleton.set_bone_pose_rotation(*bone, turn(self.mover.turns[k]));
        }
        self.skeleton.set_bone_pose_position(self.bones[0], back(self.mover.hips));
    }

    /// Plays a movement from a second of it on, over and over if it goes round; gets about for
    /// an empty name.
    #[func]
    fn turn_to(&mut self, name: GString, from: f32) {
        self.mover.turn_to(self.library.clip(&name.to_string()), from);
    }

    /// Does something once, from one second of it to another, faster or slower. `whole` lets the
    /// legs take part while the person stands; `keeps` goes on until `rest`.
    #[func]
    fn act(&mut self, name: GString, from: f32, to: f32, haste: f32, whole: bool, keeps: bool) {
        match self.library.clip(&name.to_string()) {
            Some(clip) => self.mover.act(clip, [from, to], haste, whole, keeps),
            None => godot_error!("no movement called {name}"),
        }
    }

    #[func]
    fn rest(&mut self) {
        self.mover.rest();
    }

    /// Carries the upper body as in a movement that goes round, over what the legs do: `share` of
    /// it, and `right` of that in the right arm. An empty name ends it.
    #[func]
    fn bear(&mut self, name: GString, share: f32, right: f32) {
        self.mover.bear(self.library.clip(&name.to_string()), share, right);
    }

    /// Leans the whole body, sideways and ahead, in radians.
    #[func]
    fn bow(&mut self, by: Vector2) {
        self.mover.bow = Vec2::new(by.x, by.y);
    }

    /// Seconds left of what is being done.
    #[func]
    fn left(&self) -> f32 {
        self.mover.left()
    }

    /// Forgets where the feet were.
    #[func]
    fn place(&mut self) {
        self.mover.place();
    }

    /// Brings a hand, 0 the left and 1 the right, to a place in the space of the skeleton.
    #[func]
    fn hold(&mut self, side: u32, at: Vector3, share: f32) {
        self.mover.holds[side as usize & 1] = Hold { at: vector(at), turn: None, share };
    }

    /// For the feet of who sits in a narrow hull: how far apart, as a share, and how high at least.
    #[func]
    fn narrow(&mut self, share: f32, floor: f32) {
        self.mover.narrow = (share, floor);
    }

    /// Velocity at which what is being done carries the person along: sideways and ahead.
    #[func]
    fn carried(&self) -> Vector2 {
        let v = self.mover.carried();
        Vector2::new(v.x, v.y)
    }

    #[func]
    fn hold_so(&mut self, side: u32, at: Transform3D, share: f32) {
        let q = at.basis.get_quaternion();
        self.mover.holds[side as usize & 1] = Hold { at: vector(at.origin), turn: Some(Quat::from_xyzw(q.x, q.y, q.z, q.w)), share };
    }

    /// How a handle lies in a hand, seen from it: along Y towards the thumb, the fingers along -Z.
    #[func]
    fn grasp(&mut self, side: u32, lies: Transform3D) {
        let q = lies.basis.get_quaternion();
        self.mover.grasps[side as usize & 1] = Grasp { turn: Quat::from_xyzw(q.x, q.y, q.z, q.w), at: vector(lies.origin) };
    }

    /// Leads a tool: where the right hand has it, seen from the chest, the way of its handle, how
    /// much that counts for the right and the left hand, and how far the left one is up the handle.
    #[func]
    fn wield(&mut self, at: Vector3, along: Vector3, share: Vector2, apart: f32) {
        self.mover.wield = Wield { at: vector(at), along: vector(along), share: [share.x, share.y], apart };
    }

    /// Closes or opens a hand: `open` or `grip`.
    #[func]
    fn hand(&mut self, side: u32, way: GString) {
        let e = if side == 0 { "_l" } else { "_r" };
        let Some(hand) = self.library.hands.get(&way.to_string()) else { return };
        for (bone, q) in hand.iter().filter(|(b, _)| b.ends_with(e)) {
            let k = self.skeleton.find_bone(bone);
            self.skeleton.set_bone_pose_rotation(k, turn(self.mover.finger(side as usize & 1, *q)));
        }
    }

    /// Bit 1 when the left foot came down in this frame, bit 2 for the right one.
    #[func]
    fn steps(&self) -> i32 {
        i32::from(self.mover.steps[0]) + 2 * i32::from(self.mover.steps[1])
    }

    /// Where the ball of a foot is, and as w whether it is held there.
    #[func]
    fn foot(&self, side: u32) -> Vector4 {
        let (at, held, _) = self.mover.foot(side as usize & 1);
        Vector4::new(at.x, at.y, at.z, f32::from(u8::from(held)))
    }

    /// The captured movement that is played, and its second.
    #[func]
    fn doing(&self) -> GString {
        let (name, at) = self.mover.doing();
        GString::from(&format!("{name} {at:.2}"))
    }
}
