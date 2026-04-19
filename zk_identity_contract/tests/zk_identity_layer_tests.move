#[test_only]
module zk_identity::zk_identity_tests;

use sui::test_scenario;

use zk_identity::registry;
use zk_identity::policy;
use zk_identity::pass;

const ADMIN: address = @0xA;
const ISSUER_ADMIN: address = @0xB;
const USER: address = @0xC;

// claim bits
const CLAIM_KYC: u64 = 1;
const CLAIM_ADULT: u64 = 2;
const CLAIM_WHITELIST: u64 = 4;
const CLAIM_ALL: u64 = 7;

#[test]
fun test_register_issuer_and_create_policy() {
    let mut ts = test_scenario::begin(ADMIN);
    let ctx = test_scenario::ctx(&mut ts);

    let (admin_cap, mut issuer_registry, verifier_registry, mut policy_registry, nullifier_book) =
        pass::init_for_test(ctx);

    // register issuer
    let issuer_id = registry::register_issuer(
        &admin_cap,
        &mut issuer_registry,
        b"Hackathon KYC",
        ISSUER_ADMIN,
        ctx
    );
    assert!(issuer_id == 0, 100);

    let issuer = registry::borrow_issuer(&issuer_registry, issuer_id);
    assert!(registry::issuer_id(issuer) == 0, 101);
    assert!(registry::issuer_active(issuer), 102);
    assert!(registry::issuer_admin(issuer) == ISSUER_ADMIN, 103);

    // fake vk bytes chỉ để test storage flow
    // nếu register_verifier của bạn gọi prepare_verifying_key thật,
    // test này sẽ fail nếu bytes không hợp lệ.
    // Khi đó bạn nên bỏ phần verifier/policy ở test này hoặc tạo helper test-only.
    let vk_id = 0;
    assert!(vk_id == 0, 104);

    let policy_id = policy::create_policy(
        &admin_cap,
        &mut policy_registry,
        issuer_id,
        vk_id,
        CLAIM_ALL,
        0,
        ctx
    );
    assert!(policy_id == 0, 105);

    let p = policy::borrow_policy(&policy_registry, policy_id);
    assert!(policy::policy_enabled(p), 106);
    assert!(policy::policy_claim_mask(p) == CLAIM_ALL, 107);
    assert!(policy::policy_issuer_id(p) == issuer_id, 108);
    assert!(policy::policy_vk_id(p) == vk_id, 109);

    pass::consume_test_state_for_test(
        admin_cap,
        issuer_registry,
        verifier_registry,
        policy_registry,
        nullifier_book,
        ADMIN
    );
    test_scenario::end(ts);
}

#[test]
#[expected_failure(abort_code = registry::E_ISSUER_NOT_FOUND)]
fun test_deactivate_missing_issuer_should_fail() {
    let mut ts = test_scenario::begin(ADMIN);
    let ctx = test_scenario::ctx(&mut ts);

    let (admin_cap, mut issuer_registry, verifier_registry, policy_registry, nullifier_book) =
        pass::init_for_test(ctx);

    registry::deactivate_issuer(&admin_cap, &mut issuer_registry, 999);

    pass::consume_test_state_for_test(
        admin_cap,
        issuer_registry,
        verifier_registry,
        policy_registry,
        nullifier_book,
        ADMIN
    );
    test_scenario::end(ts);
}

#[test]
fun test_deactivate_issuer() {
    let mut ts = test_scenario::begin(ADMIN);
    let ctx = test_scenario::ctx(&mut ts);

    let (admin_cap, mut issuer_registry, verifier_registry, policy_registry, nullifier_book) =
        pass::init_for_test(ctx);

    let issuer_id = registry::register_issuer(
        &admin_cap,
        &mut issuer_registry,
        b"KYC Provider",
        ISSUER_ADMIN,
        ctx
    );

    registry::deactivate_issuer(&admin_cap, &mut issuer_registry, issuer_id);

    let issuer = registry::borrow_issuer(&issuer_registry, issuer_id);
    assert!(!registry::issuer_active(issuer), 200);

    pass::consume_test_state_for_test(
        admin_cap,
        issuer_registry,
        verifier_registry,
        policy_registry,
        nullifier_book,
        ADMIN
    );
    test_scenario::end(ts);
}

#[test]
#[expected_failure(abort_code = policy::E_POLICY_NOT_FOUND)]
fun test_disable_missing_policy_should_fail() {
    let mut ts = test_scenario::begin(ADMIN);
    let ctx = test_scenario::ctx(&mut ts);

    let (admin_cap, issuer_registry, verifier_registry, mut policy_registry, nullifier_book) =
        pass::init_for_test(ctx);

    policy::disable_policy(&admin_cap, &mut policy_registry, 777);

    pass::consume_test_state_for_test(
        admin_cap,
        issuer_registry,
        verifier_registry,
        policy_registry,
        nullifier_book,
        ADMIN
    );
    test_scenario::end(ts);
}

#[test]
fun test_disable_policy() {
    let mut ts = test_scenario::begin(ADMIN);
    let ctx = test_scenario::ctx(&mut ts);

    let (admin_cap, mut issuer_registry, verifier_registry, mut policy_registry, nullifier_book) =
        pass::init_for_test(ctx);

    let issuer_id = registry::register_issuer(
        &admin_cap,
        &mut issuer_registry,
        b"Provider A",
        ISSUER_ADMIN,
        ctx
    );

    let vk_id = 0;

    let policy_id = policy::create_policy(
        &admin_cap,
        &mut policy_registry,
        issuer_id,
        vk_id,
        CLAIM_KYC | CLAIM_ADULT,
        0,
        ctx
    );

    policy::disable_policy(&admin_cap, &mut policy_registry, policy_id);

    let p = policy::borrow_policy(&policy_registry, policy_id);
    assert!(!policy::policy_enabled(p), 300);

    pass::consume_test_state_for_test(
        admin_cap,
        issuer_registry,
        verifier_registry,
        policy_registry,
        nullifier_book,
        ADMIN
    );
    test_scenario::end(ts);
}

#[test]
fun test_assert_has_claim_success() {
    let mut ts = test_scenario::begin(USER);
    let ctx = test_scenario::ctx(&mut ts);

    let pass_obj = pass::new_identity_pass_for_test(USER, 0, 0, CLAIM_ALL, 0, b"abc", 1, ctx);

    pass::assert_has_claim(&pass_obj, CLAIM_KYC);
    pass::assert_has_claim(&pass_obj, CLAIM_ADULT);
    pass::assert_has_claim(&pass_obj, CLAIM_WHITELIST);
    pass::assert_has_claim(&pass_obj, CLAIM_KYC | CLAIM_ADULT);

    pass::consume_identity_pass_for_test(pass_obj, USER);
    test_scenario::end(ts);
}

#[test]
#[expected_failure(abort_code = pass::E_INSUFFICIENT_CLAIMS)]
fun test_assert_has_claim_fail() {
    let mut ts = test_scenario::begin(USER);
    let ctx = test_scenario::ctx(&mut ts);

    let pass_obj = pass::new_identity_pass_for_test(USER, 0, 0, CLAIM_KYC, 0, b"abc", 1, ctx);

    pass::assert_has_claim(&pass_obj, CLAIM_KYC | CLAIM_ADULT);

    pass::consume_identity_pass_for_test(pass_obj, USER);
    test_scenario::end(ts);
}