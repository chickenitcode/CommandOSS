use color_eyre::eyre::{eyre, Result};
use serde_json::Value;
use std::env;
use std::fs;
use std::path::PathBuf;
use sui_circom_bridge::{print_usage, run, BridgeArgs};

#[tokio::main]
async fn main() -> Result<()> {
	color_eyre::install()?;

	let mut args = env::args().skip(1);
	let mut wasm: Option<PathBuf> = None;
	let mut r1cs: Option<PathBuf> = None;
	let mut input_path: Option<PathBuf> = None;
	let mut zkey: Option<PathBuf> = None;

	while let Some(a) = args.next() {
		match a.as_str() {
			"--wasm" => wasm = Some(PathBuf::from(args.next().ok_or_else(|| eyre!("--wasm needs path"))?)),
			"--r1cs" => r1cs = Some(PathBuf::from(args.next().ok_or_else(|| eyre!("--r1cs needs path"))?)),
			"--input" => {
				input_path = Some(PathBuf::from(args.next().ok_or_else(|| eyre!("--input needs path"))?))
			}
			"--zkey" => zkey = Some(PathBuf::from(args.next().ok_or_else(|| eyre!("--zkey needs path"))?)),
			"-h" | "--help" => {
				print_usage();
				return Ok(());
			}
			other => return Err(eyre!("unknown arg: {} (try --help)", other)),
		}
	}

	let wasm = wasm.ok_or_else(|| eyre!("missing --wasm"))?;
	let r1cs = r1cs.ok_or_else(|| eyre!("missing --r1cs"))?;
	let input_path = input_path.ok_or_else(|| eyre!("missing --input"))?;

	let input_str = fs::read_to_string(&input_path)?;
	let input_json: Value = serde_json::from_str(&input_str)?;

	run(BridgeArgs {
		wasm,
		r1cs,
		input_json,
		zkey,
	})
}
