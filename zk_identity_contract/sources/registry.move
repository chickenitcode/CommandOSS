module zk_identity::registry;

use sui::table::{Self as table, Table};

const E_ISSUER_NOT_FOUND: u64 = 1;
const E_ISSUER_INACTIVE: u64 = 2;
const E_ALREADY_EXISTS: u64 = 3;

public struct AdminCap has key {
    id: sui::object::UID
}

public struct IssuerRecord has store {
    issuer_id: u64,
    admin: address,
    active: bool,
    name: vector<u8>
}

public struct IssuerRegistry has key {
    id: sui::object::UID,
    issuers: Table<u64, IssuerRecord>,
    next_id: u64
}

public fun register_issuer(
    _cap: &AdminCap,
    registry: &mut IssuerRegistry,
    name: vector<u8>,
    admin: address,
    _ctx: &mut sui::tx_context::TxContext
): u64 {
    let issuer_id = registry.next_id;
    assert!(!table::contains(&registry.issuers, issuer_id), E_ALREADY_EXISTS);

    table::add(
        &mut registry.issuers,
        issuer_id,
        IssuerRecord {
            issuer_id,
            admin,
            active: true,
            name
        }
    );
    registry.next_id = issuer_id + 1;
    issuer_id
}

public fun deactivate_issuer(
    _cap: &AdminCap,
    registry: &mut IssuerRegistry,
    issuer_id: u64
) {
    assert!(table::contains(&registry.issuers, issuer_id), E_ISSUER_NOT_FOUND);
    let issuer = table::borrow_mut(&mut registry.issuers, issuer_id);
    assert!(issuer.active, E_ISSUER_INACTIVE);
    issuer.active = false;
}

public fun borrow_issuer(
    registry: &IssuerRegistry,
    issuer_id: u64
): &IssuerRecord {
    assert!(table::contains(&registry.issuers, issuer_id), E_ISSUER_NOT_FOUND);
    table::borrow(&registry.issuers, issuer_id)
}

public fun issuer_active(issuer: &IssuerRecord): bool {
    issuer.active
}

public fun issuer_id(issuer: &IssuerRecord): u64 {
    issuer.issuer_id
}

public fun issuer_admin(issuer: &IssuerRecord): address {
    issuer.admin
}

public fun create_admin_cap(ctx: &mut sui::tx_context::TxContext): AdminCap {
    AdminCap { id: sui::object::new(ctx) }
}

public(package) fun transfer_admin_cap(cap: AdminCap, recipient: address) {
    sui::transfer::transfer(cap, recipient)
}

#[test_only]
public(package) fun transfer_admin_cap_for_test(cap: AdminCap, recipient: address) {
    sui::transfer::transfer(cap, recipient)
}

public(package) fun create_and_share_registry(ctx: &mut sui::tx_context::TxContext) {
    let registry = IssuerRegistry {
        id: sui::object::new(ctx),
        issuers: table::new(ctx),
        next_id: 0
    };
    sui::transfer::share_object(registry);
}

#[test_only]
public fun new_registry_for_test(ctx: &mut sui::tx_context::TxContext): IssuerRegistry {
    IssuerRegistry {
        id: sui::object::new(ctx),
        issuers: table::new(ctx),
        next_id: 0
    }
}

#[test_only]
public(package) fun transfer_registry_for_test(registry: IssuerRegistry, recipient: address) {
    sui::transfer::transfer(registry, recipient)
}
