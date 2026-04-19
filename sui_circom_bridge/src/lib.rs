//! Circom (wasm + r1cs) → Groth16 BN254 → hex bytes for Sui `sui::groth16`:
//! - `prepare_verifying_key` / `register_verifier`: **Arkworks canonical compressed** `VerifyingKey`.
//! - `proof_points_from_bytes`: same encoding for `Proof` (A ∈ G1, B ∈ G2, C ∈ G1).
//! - `public_proof_inputs_from_bytes`: **concatenation** of **32-byte little-endian** field elements (Fr).
//!
//! `CircomConfig::new` argument order matches ark-circom: **(wasm_path, r1cs_path)**.

use ark_bn254::{Bn254, Fr};
use ark_circom::{read_zkey, CircomBuilder, CircomConfig, CircomReduction};
use ark_ff::{BigInteger, PrimeField};
use ark_groth16::Groth16;
use ark_relations::r1cs::ConstraintMatrices;
use ark_serialize::CanonicalSerialize;
use ark_snark::SNARK;
use ark_std::rand::thread_rng;
use ark_std::UniformRand;
use color_eyre::eyre::{ensure, eyre, Result};
use num_bigint::BigInt;
use serde_json::Value;
use std::fs::File;
use std::path::PathBuf;

type GrothC = Groth16<Bn254, CircomReduction>;

fn bytes_to_hex(bytes: &[u8]) -> String {
	bytes.iter().map(|b| format!("{:02x}", b)).collect()
}

/// BN254 scalar as **32 bytes, little-endian** (Sui `public_proof_inputs_from_bytes`).
fn field_to_32byte_le(fr: Fr) -> [u8; 32] {
	let bi = fr.into_bigint();
	let mut le = bi.to_bytes_le();
	debug_assert!(le.len() <= 32, "BN254 scalar must fit in 32 bytes");
	le.resize(32, 0);
	let mut out = [0u8; 32];
	out.copy_from_slice(&le[..32]);
	out
}

fn public_inputs_concat_hex(inputs: &[Fr]) -> String {
	let mut v = Vec::with_capacity(32 * inputs.len());
	for x in inputs {
		v.extend_from_slice(&field_to_32byte_le(*x));
	}
	bytes_to_hex(&v)
}

fn json_value_to_bigint(v: &Value) -> Result<BigInt> {
	match v {
		Value::Number(n) => {
			if let Some(u) = n.as_u64() {
				Ok(BigInt::from(u))
			} else if let Some(i) = n.as_i64() {
				Ok(BigInt::from(i))
			} else {
				Err(eyre!("JSON number too large; use string for big integers"))
			}
		}
		Value::String(s) => BigInt::parse_bytes(s.trim().as_bytes(), 10).ok_or_else(|| {
			eyre!("invalid decimal string for field input: {}", s)
		}),
		_ => Err(eyre!("JSON value must be number or string (decimal)")),
	}
}

fn apply_json_inputs(builder: &mut CircomBuilder<Fr>, json: &Value) -> Result<()> {
	let obj = json
		.as_object()
		.ok_or_else(|| eyre!("input JSON must be an object {{ \"signal_name\": value, ... }}"))?;
	for (k, v) in obj {
		let bi = json_value_to_bigint(v)?;
		builder.push_input(k, bi);
	}
	Ok(())
}

fn serialize_vk(vk: &ark_groth16::VerifyingKey<Bn254>) -> Result<Vec<u8>> {
	let mut buf = Vec::new();
	vk.serialize_compressed(&mut buf)
		.map_err(|e| eyre!("vk serialize: {}", e))?;
	Ok(buf)
}

fn serialize_proof(proof: &ark_groth16::Proof<Bn254>) -> Result<Vec<u8>> {
	let mut buf = Vec::new();
	proof
		.serialize_compressed(&mut buf)
		.map_err(|e| eyre!("proof serialize: {}", e))?;
	Ok(buf)
}

fn run_trusted_setup(wasm: &PathBuf, r1cs: &PathBuf, input: &Value) -> Result<()> {
	let cfg = CircomConfig::<Fr>::new(wasm, r1cs)?;
	let mut builder = CircomBuilder::new(cfg);
	apply_json_inputs(&mut builder, input)?;

	let mut rng = thread_rng();
	let pk = GrothC::generate_random_parameters_with_reduction(builder.setup(), &mut rng)?;
	let circom = builder.build()?;
	let public = circom
		.get_public_inputs()
		.ok_or_else(|| eyre!("no public inputs (witness missing?)"))?;

	let proof = GrothC::prove(&pk, circom, &mut rng)?;

	let vk_bytes = serialize_vk(&pk.vk)?;
	let proof_bytes = serialize_proof(&proof)?;
	let pub_hex = public_inputs_concat_hex(&public);

	println!("{}", bytes_to_hex(&vk_bytes));
	println!("{}", bytes_to_hex(&proof_bytes));
	println!("{}", pub_hex);

	Ok(())
}

fn run_with_zkey(
	wasm: &PathBuf,
	r1cs: &PathBuf,
	zkey: &PathBuf,
	input: &Value,
) -> Result<()> {
	let mut zf = File::open(zkey)?;
	let (pk, matrices): (_, ConstraintMatrices<Fr>) = read_zkey(&mut zf)
		.map_err(|e| eyre!("read_zkey: {:?}", e))?;

	let cfg = CircomConfig::<Fr>::new(wasm, r1cs)?;
	let mut builder = CircomBuilder::new(cfg);
	apply_json_inputs(&mut builder, input)?;
	let circom = builder.build()?;

	let witness = circom
		.witness
		.as_ref()
		.ok_or_else(|| eyre!("witness not computed"))?;

	let num_inputs = matrices.num_instance_variables;
	let num_constraints = matrices.num_constraints;
	ensure!(
		witness.len() >= num_inputs,
		"witness shorter than num_instance_variables"
	);

	let mut rng = thread_rng();
	let r = Fr::rand(&mut rng);
	let s = Fr::rand(&mut rng);

	let proof = GrothC::create_proof_with_reduction_and_matrices(
		&pk,
		r,
		s,
		&matrices,
		num_inputs,
		num_constraints,
		witness.as_slice(),
	)
	.map_err(|e| eyre!("prove: {:?}", e))?;

	let public: Vec<Fr> = witness[1..num_inputs].to_vec();

	let vk_bytes = serialize_vk(&pk.vk)?;
	let proof_bytes = serialize_proof(&proof)?;
	let pub_hex = public_inputs_concat_hex(&public);

	println!("{}", bytes_to_hex(&vk_bytes));
	println!("{}", bytes_to_hex(&proof_bytes));
	println!("{}", pub_hex);

	Ok(())
}

/// Arguments for [`run`]: circuit paths and witness JSON (object of signal names → values).
pub struct BridgeArgs {
	pub wasm: PathBuf,
	pub r1cs: PathBuf,
	pub input_json: Value,
	pub zkey: Option<PathBuf>,
}

/// Prints vk (line 1), proof (line 2), public inputs hex (line 3) to stdout.
pub fn run(args: BridgeArgs) -> Result<()> {
	let BridgeArgs {
		wasm,
		r1cs,
		input_json,
		zkey,
	} = args;
	if let Some(z) = zkey {
		run_with_zkey(&wasm, &r1cs, &z, &input_json)
	} else {
		run_trusted_setup(&wasm, &r1cs, &input_json)
	}
}

pub fn print_usage() {
	eprintln!(
		"Usage:\n  sui_circom_bridge --wasm <circuit.wasm> --r1cs <circuit.r1cs> --input <input.json> [--zkey <circuit.zkey>]\n\n\
		 First line stdout: verifying key (hex, ark compressed VerifyingKey<Bn254>)\n\
		 Second line:       proof (hex, ark compressed Proof<Bn254>)\n\
		 Third line:        public inputs (hex, 32-byte LE Fr scalars concatenated)\n\n\
		 Without --zkey: local Groth16 trusted setup (NOT for production; dev only).\n\
		 With --zkey:      proving key from SnarkJS-compatible .zkey (must match wasm/r1cs)."
	);
}
