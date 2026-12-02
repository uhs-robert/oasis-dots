//! the wake-word listener, `voxcmd wake listen`: capture, scorer, decider, pause gate, the confirmation and run-ins
pub mod decider;
pub mod gate;
pub mod listen;
pub mod models;
pub mod run_in;
pub mod scorer;
pub mod settings;
pub mod state;
pub mod utterance;
