module zk_identity::verifier;

use zk_identity::registry::AdminCap;

use sui::groth16::{Self as groth16, PreparedVerifyingKey};
use sui::table::{Self as table, Table};

const E_VK_NOT_FOUND: u64 = 1;
const E_VK_INACTIVE: u64 = 2;
const E_ALREADY_EXISTS: u64 = 3;

public struct VerifierRecord has store {
    vk_id: u64,
    prepared_vk: PreparedVerifyingKey,
    active: bool
}

public struct VerifierRegistry has key {
    id: sui::object::UID,
    verifiers: Table<u64, VerifierRecord>,
    next_id: u64
}

public fun register_verifier(
    _cap: &AdminCap,
    registry: &mut VerifierRegistry,
    vk_bytes: vector<u8>,
    _ctx: &mut sui::tx_context::TxContext
): u64 {
    let curve = groth16::bn254();
    let prepared_vk = groth16::prepare_verifying_key(&curve, &vk_bytes);
    let vk_id = registry.next_id;
    assert!(!table::contains(&registry.verifiers, vk_id), E_ALREADY_EXISTS);

    table::add(
        &mut registry.verifiers,
        vk_id,
        VerifierRecord {
            vk_id,
            prepared_vk,
            active: true
        }
    );
    registry.next_id = vk_id + 1;
    vk_id
}

public fun deactivate_verifier(
    _cap: &AdminCap,
    registry: &mut VerifierRegistry,
    vk_id: u64
) {
    assert!(table::contains(&registry.verifiers, vk_id), E_VK_NOT_FOUND);
    let verifier = table::borrow_mut(&mut registry.verifiers, vk_id);
    assert!(verifier.active, E_VK_INACTIVE);
    verifier.active = false;
}

public fun borrow_verifier(
    registry: &VerifierRegistry,
    vk_id: u64
): &VerifierRecord {
    assert!(table::contains(&registry.verifiers, vk_id), E_VK_NOT_FOUND);
    table::borrow(&registry.verifiers, vk_id)
}

public fun verifier_active(verifier: &VerifierRecord): bool {
    verifier.active
}

public fun verifier_prepared_vk(verifier: &VerifierRecord): &PreparedVerifyingKey {
    &verifier.prepared_vk
}

public(package) fun create_and_share_registry(ctx: &mut sui::tx_context::TxContext) {
    let registry = VerifierRegistry {
        id: sui::object::new(ctx),
        verifiers: table::new(ctx),
        next_id: 0
    };
    sui::transfer::share_object(registry);
}

#[test_only]
public fun new_registry_for_test(ctx: &mut sui::tx_context::TxContext): VerifierRegistry {
    VerifierRegistry {
        id: sui::object::new(ctx),
        verifiers: table::new(ctx),
        next_id: 0
    }
}

#[test_only]
public(package) fun transfer_registry_for_test(registry: VerifierRegistry, recipient: address) {
    sui::transfer::transfer(registry, recipient)
}
