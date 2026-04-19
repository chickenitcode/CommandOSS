pragma circom 2.1.6;

include "../../node_modules/circomlib/circuits/comparators.circom";
include "../../node_modules/circomlib/circuits/bitify.circom";



template IdentityLayer() {
    // Private inputs
    //basic info
    signal input age;
    signal input age_minus_18;
    signal input kyc;
    signal input whitelist;
    //time info -> check han su dung
    signal input expiry;
    signal input expiry_delta;

    //nullifier binding -> linear
    signal input secret;

    // Public inputs
    signal input current_time;
    signal input nullifier;

    // Optional public output
    //signal output valid;

    // 1. Enforce boolean fields
    kyc * (kyc - 1) === 0;
    whitelist * (whitelist - 1) === 0;

    kyc === 1;
    whitelist === 1;

    // 2. Enforce age >= 18 by decomposition
    age === age_minus_18 + 18;

    // Limit age_minus_18 to 8 bits (0..255)
    component ageBits = Num2Bits(8);
    ageBits.in <== age_minus_18;

    // Limit age to 8 bits too
    component ageFullBits = Num2Bits(8);
    ageFullBits.in <== age;

    // 3. Enforce expiry >= current_time
    expiry === current_time + expiry_delta;

    // Limit expiry_delta to 32 bits
    component expiryBits = Num2Bits(32);
    expiryBits.in <== expiry_delta;

    // 4. Simple nullifier binding
    nullifier === secret * 7 + 13;

    // 5. Credential validity flag
    //valid <== kyc * whitelist;
    //valid === 1;
}

component main {public [current_time, nullifier]} = IdentityLayer();