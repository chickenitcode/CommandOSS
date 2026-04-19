module zk_identity::policy;

use zk_identity::registry::AdminCap;

use sui::table::{Self as table, Table};

const E_POLICY_NOT_FOUND: u64 = 1;
const E_POLICY_DISABLED: u64 = 2;
const E_ALREADY_EXISTS: u64 = 3;

public struct Policy has store {
    policy_id: u64,
    issuer_id: u64,
    vk_id: u64,
    claim_mask: u64,
    pass_kind: u8,
    enabled: bool
}

public struct PolicyRegistry has key {
    id: sui::object::UID,
    policies: Table<u64, Policy>,
    next_id: u64
}

public fun create_policy(
    _cap: &AdminCap,
    registry: &mut PolicyRegistry,
    issuer_id: u64,
    vk_id: u64,
    claim_mask: u64,
    pass_kind: u8,
    _ctx: &mut sui::tx_context::TxContext
): u64 {
    let policy_id = registry.next_id;
    assert!(!table::contains(&registry.policies, policy_id), E_ALREADY_EXISTS);

    table::add(
        &mut registry.policies,
        policy_id,
        Policy {
            policy_id,
            issuer_id,
            vk_id,
            claim_mask,
            pass_kind,
            enabled: true
        }
    );
    registry.next_id = policy_id + 1;
    policy_id
}

public fun disable_policy(
    _cap: &AdminCap,
    registry: &mut PolicyRegistry,
    policy_id: u64
) {
    assert!(table::contains(&registry.policies, policy_id), E_POLICY_NOT_FOUND);
    let policy = table::borrow_mut(&mut registry.policies, policy_id);
    assert!(policy.enabled, E_POLICY_DISABLED);
    policy.enabled = false;
}

public fun borrow_policy(
    registry: &PolicyRegistry,
    policy_id: u64
): &Policy {
    assert!(table::contains(&registry.policies, policy_id), E_POLICY_NOT_FOUND);
    table::borrow(&registry.policies, policy_id)
}

public fun policy_enabled(policy: &Policy): bool {
    policy.enabled
}

public fun policy_issuer_id(policy: &Policy): u64 {
    policy.issuer_id
}

public fun policy_vk_id(policy: &Policy): u64 {
    policy.vk_id
}

public fun policy_claim_mask(policy: &Policy): u64 {
    policy.claim_mask
}

public fun policy_pass_kind(policy: &Policy): u8 {
    policy.pass_kind
}

public fun policy_id(policy: &Policy): u64 {
    policy.policy_id
}

public(package) fun create_and_share_registry(ctx: &mut sui::tx_context::TxContext) {
    let registry = PolicyRegistry {
        id: sui::object::new(ctx),
        policies: table::new(ctx),
        next_id: 0
    };
    sui::transfer::share_object(registry);
}

#[test_only]
public fun new_registry_for_test(ctx: &mut sui::tx_context::TxContext): PolicyRegistry {
    PolicyRegistry {
        id: sui::object::new(ctx),
        policies: table::new(ctx),
        next_id: 0
    }
}

#[test_only]
public(package) fun transfer_registry_for_test(registry: PolicyRegistry, recipient: address) {
    sui::transfer::transfer(registry, recipient)
}
