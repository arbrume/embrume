//! How people move. `library` holds the captured movements, `matching` finds the moment of them
//! that suits what the person does, `limbs` bends legs and arms, `mover` puts it all together.
pub mod library;
pub mod limbs;
pub mod matching;
pub mod mover;
pub mod spring;
