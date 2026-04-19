module zk_identity::pass;

use zk_identity::policy::{Self as policy, PolicyRegistry};
use zk_identity::registry::{Self as registry, AdminCap, IssuerRegistry};
use zk_identity::verifier::{Self as verifier, VerifierRegistry};

use sui::event;
use sui::groth16;
use sui::table::{Self as table, Table};


//value for debug
const E_POLICY_DISABLED: u64 = 1;
const E_ISSUER_INACTIVE: u64 = 2;
const E_VK_INACTIVE: u64 = 3;

const E_NULLIFIER_USED: u64 = 4;
const E_PROOF_INVALID: u64 = 5;
const E_INSUFFICIENT_CLAIMS: u64 = 6;

public struct IdentityPass has key, store {
    id: sui::object::UID,
    owner: address,
    policy_id: u64,
    issuer_id: u64,
    claim_mask: u64,
    pass_kind: u8,
    nullifier: vector<u8>,
    issued_at_epoch: u64
}

public struct NullifierBook has key {
    id: sui::object::UID,
    used: Table<vector<u8>, bool>
}

public struct ProofVerified has copy, drop {
    policy_id: u64,
    issuer_id: u64,
    vk_id: u64,
    nullifier: vector<u8>,
    owner: address,
    issued_at_epoch: u64
}

fun init(ctx: &mut sui::tx_context::TxContext) {
    let cap: AdminCap = registry::create_admin_cap(ctx);
    registry::transfer_admin_cap(cap, sui::tx_context::sender(ctx));

    registry::create_and_share_registry(ctx);
    verifier::create_and_share_registry(ctx);
    policy::create_and_share_registry(ctx);

    let nullifier_book = NullifierBook {
        id: sui::object::new(ctx),
        used: table::new(ctx)
    };
    sui::transfer::share_object(nullifier_book);
}

public fun submit_identity_proof(
    policy_registry: &PolicyRegistry,
    issuer_registry: &IssuerRegistry,
    verifier_registry: &VerifierRegistry,
    nullifier_book: &mut NullifierBook,
    policy_id: u64,
    nullifier: vector<u8>,
    proof_bytes: vector<u8>,
    public_inputs_bytes: vector<u8>,
    ctx: &mut sui::tx_context::TxContext
) {
    let policy = policy::borrow_policy(policy_registry, policy_id);
    assert!(policy::policy_enabled(policy), E_POLICY_DISABLED);

    let issuer = registry::borrow_issuer(issuer_registry, policy::policy_issuer_id(policy));
    assert!(registry::issuer_active(issuer), E_ISSUER_INACTIVE);

    let verifier = verifier::borrow_verifier(verifier_registry, policy::policy_vk_id(policy));
    assert!(verifier::verifier_active(verifier), E_VK_INACTIVE);

    let proof = groth16::proof_points_from_bytes(proof_bytes);
    let inputs = groth16::public_proof_inputs_from_bytes(public_inputs_bytes);

    let curve = groth16::bn254();
    let ok = groth16::verify_groth16_proof(
        &curve,
        verifier::verifier_prepared_vk(verifier),
        &inputs,
        &proof
    );
    assert!(ok, E_PROOF_INVALID);

    let nullifier_for_book = nullifier;
    let nullifier_for_pass = nullifier;
    let nullifier_for_event = nullifier;
    assert!(!table::contains(&nullifier_book.used, nullifier_for_book), E_NULLIFIER_USED);
    table::add(&mut nullifier_book.used, nullifier_for_book, true);

    let sender = sui::tx_context::sender(ctx);
    let epoch = sui::tx_context::epoch(ctx);
    let pass = IdentityPass {
        id: sui::object::new(ctx),
        owner: sender,
        policy_id,
        issuer_id: policy::policy_issuer_id(policy),
        claim_mask: policy::policy_claim_mask(policy),
        pass_kind: policy::policy_pass_kind(policy),
        nullifier: nullifier_for_pass,
        issued_at_epoch: epoch
    };
    sui::transfer::transfer(pass, sender);

    event::emit(ProofVerified {
        policy_id,
        issuer_id: policy::policy_issuer_id(policy),
        vk_id: policy::policy_vk_id(policy),
        nullifier: nullifier_for_event,
        owner: sender,
        issued_at_epoch: epoch
    });
}

public fun assert_has_claim(pass: &IdentityPass, required_mask: u64) {
    assert!(pass.claim_mask & required_mask == required_mask, E_INSUFFICIENT_CLAIMS)
}

#[test_only]
public fun init_for_test(
    ctx: &mut sui::tx_context::TxContext
): (
    AdminCap,
    IssuerRegistry,
    VerifierRegistry,
    PolicyRegistry,
    NullifierBook
) {
    let admin_cap = registry::create_admin_cap(ctx);
    let issuer_registry = registry::new_registry_for_test(ctx);
    let verifier_registry = verifier::new_registry_for_test(ctx);
    let policy_registry = policy::new_registry_for_test(ctx);
    let nullifier_book = NullifierBook {
        id: sui::object::new(ctx),
        used: table::new(ctx)
    };
    (
        admin_cap,
        issuer_registry,
        verifier_registry,
        policy_registry,
        nullifier_book
    )
}

#[test_only]
public fun new_identity_pass_for_test(
    owner: address,
    policy_id: u64,
    issuer_id: u64,
    claim_mask: u64,
    pass_kind: u8,
    nullifier: vector<u8>,
    issued_at_epoch: u64,
    ctx: &mut sui::tx_context::TxContext
): IdentityPass {
    IdentityPass {
        id: sui::object::new(ctx),
        owner,
        policy_id,
        issuer_id,
        claim_mask,
        pass_kind,
        nullifier,
        issued_at_epoch
    }
}

#[test_only]
public fun consume_identity_pass_for_test(pass: IdentityPass, recipient: address) {
    sui::transfer::transfer(pass, recipient)
}

#[test_only]
public fun consume_test_state_for_test(
    admin_cap: AdminCap,
    issuer_registry: IssuerRegistry,
    verifier_registry: VerifierRegistry,
    policy_registry: PolicyRegistry,
    nullifier_book: NullifierBook,
    recipient: address
) {
    registry::transfer_admin_cap_for_test(admin_cap, recipient);
    registry::transfer_registry_for_test(issuer_registry, recipient);
    verifier::transfer_registry_for_test(verifier_registry, recipient);
    policy::transfer_registry_for_test(policy_registry, recipient);
    sui::transfer::transfer(nullifier_book, recipient);
}
