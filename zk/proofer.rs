use std::fs;
use std::path::PathBuf;

use ark_bn254::{Bn254, Fr};
use ark_circom::CircomBuilder;
use ark_circom::CircomConfig;
use ark_groth16::{Groth16, prepare_verifying_key};
use ark_serialize::CanonicalSerialize;
use ark_snark::SNARK;
use color_eyre::eyre::{eyre, Context};
use rand::rngs::StdRng;
use rand::SeedableRng;
use serde::Deserialize;

/// Witness + public inputs for `circuits/identity.circom` (read from `proofer-input.json` by default).
#[derive(Debug, Deserialize)]
struct ProoferInput {
    age: u64,
    age_minus_18: u64,
    kyc: u64,
    whitelist: u64,
    expiry: u64,
    expiry_delta: u64,
    secret: u64,
    current_time: u64,
    nullifier: u64,
}

fn default_input_path() -> PathBuf {
    PathBuf::from("proofer-input.json")
}

fn read_input() -> color_eyre::Result<ProoferInput> {
    let path = std::env::var("PROOFER_INPUT")
        .map(PathBuf::from)
        .unwrap_or_else(|_| default_input_path());
    let raw = fs::read_to_string(&path).wrap_err_with(|| format!("failed to read {}", path.display()))?;
    let parsed: ProoferInput =
        serde_json::from_str(&raw).wrap_err_with(|| format!("invalid JSON in {}", path.display()))?;
    Ok(parsed)
}

fn fr_bytes_hex(value: Fr) -> color_eyre::Result<String> {
    let mut buf = Vec::new();
    value
        .serialize_compressed(&mut buf)
        .map_err(|e| eyre!("serialize field element: {e}"))?;
    Ok(hex::encode(buf))
}

#[tokio::main]
async fn main() -> color_eyre::Result<()> {
    color_eyre::install()?;
    let input = read_input()?;

    let cfg = CircomConfig::<Fr>::new("build/identity_js/identity.wasm", "build/identity.r1cs")
        .map_err(|e| eyre!("circom config: {e}"))?;
    let mut builder = CircomBuilder::<Fr>::new(cfg);

    builder.push_input("age", input.age);
    builder.push_input("age_minus_18", input.age_minus_18);
    builder.push_input("kyc", input.kyc);
    builder.push_input("whitelist", input.whitelist);
    builder.push_input("expiry", input.expiry);
    builder.push_input("expiry_delta", input.expiry_delta);
    builder.push_input("secret", input.secret);
    builder.push_input("current_time", input.current_time);
    builder.push_input("nullifier", input.nullifier);

    let circuit = builder.setup();

    let mut rng: StdRng = SeedableRng::from_seed([0; 32]);
    let pk = Groth16::<Bn254>::generate_random_parameters_with_reduction(circuit, &mut rng)
        .map_err(|e| eyre!("generate parameters: {e}"))?;

    let circuit = builder.build().map_err(|e| eyre!("build circuit: {e}"))?;
    let public_inputs = circuit
        .get_public_inputs()
        .ok_or_else(|| eyre!("public inputs unavailable (witness may be inconsistent)"))?;

    let proof = Groth16::<Bn254>::prove(&pk, circuit, &mut rng).map_err(|e| eyre!("prove: {e}"))?;

    let pvk = prepare_verifying_key(&pk.vk);
    let verified = Groth16::<Bn254>::verify_with_processed_vk(&pvk, &public_inputs, &proof)
        .map_err(|e| eyre!("verify: {e}"))?;
    if !verified {
        return Err(eyre!("local verification failed"));
    }

    let mut pk_bytes = Vec::new();
    pk.vk
        .serialize_compressed(&mut pk_bytes)
        .map_err(|e| eyre!("serialize vk: {e}"))?;
    println!("Verifying key: {}", hex::encode(pk_bytes));

    let mut proof_serialized = Vec::new();
    proof
        .serialize_compressed(&mut proof_serialized)
        .map_err(|e| eyre!("serialize proof: {e}"))?;
    println!("Proof: {}", hex::encode(proof_serialized));

    let mut public_inputs_serialized = Vec::new();
    public_inputs.iter().for_each(|input| {
        input
            .serialize_compressed(&mut public_inputs_serialized)
            .expect("serialize public input");
    });
    println!("Public inputs: {}", hex::encode(public_inputs_serialized));

    let nullifier_fr = Fr::from(input.nullifier);
    println!("Nullifier bytes: {}", fr_bytes_hex(nullifier_fr)?);

    Ok(())
}
