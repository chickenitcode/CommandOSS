# ZK Identity — hướng dẫn VK, đăng ký verifier trên Sui và dữ liệu gửi frontend

1. Lỗi thường gặp: register_verifier fail ở groth16::prepare_verifying_key

---

- Abort code 0 trên chain = EInvalidVerifyingKey (sui::groth16).
- Nguyên nhân hay gặp: tham số vk_bytes KHÔNG phải verifying key thật (ví dụ dùng
vector[1,2,3] hoặc hex ngắn / sai format).
- Chain cần: Arkworks canonical COMPRESSED serialization của VerifyingKey
(thường hàng trăm byte), khớp với module sui::groth16::prepare_verifying_key.

1. Sinh đúng vk / proof / public inputs (hex cho Sui)

---

- Rust: ở thư mục gốc repo có `rust-toolchain.toml` cố định **1.88.0**. Khi chạy
`cargo` trong `zk/` hoặc `sui_circom_bridge/`, `rustup` sẽ chọn (và có thể tải)
toolchain đó. Lý do: `ark-circom` kéo **wasmer 4.x**, vốn tham chiếu symbol
`__rust_probestack`; từ Rust **1.89** trở đi symbol này không còn xuất hiện như
wasmer mong đợi nên bước link release có thể lỗi `undefined symbol: __rust_probestack`.
Nếu bỏ qua `rust-toolchain.toml` và dùng Rust quá mới, cần đổi toolchain hoặc
chờ bản wasmer/ark-circom tương thích (wasmer đã xử lý ở nhánh mới hơn).
- Biên dịch circuit (trong thư mục zk):
    circom circuits/identity.circom --r1cs --wasm --sym -o build

- Kỳ vọng artifact (tên mặc định từ Circom):
    build/identity_js/identity.wasm
    build/identity.r1cs
- Chỉnh witness trong: inputs/input.json
- Chạy bridge (wrapper mặc định đường dẫn):
    cd zk && cargo run --release
  Hoặc dùng trực tiếp sui_circom_bridge với --wasm / --r1cs / --input (và tùy chọn --zkey).
- Stdout gồm 3 dòng:
  Dòng 1: hex VERIFYING KEY  → dùng cho register_verifier (vk_bytes).
  Dòng 2: hex PROOF         → user submit (proof_bytes).
  Dòng 3: hex PUBLIC INPUTS → nối các scalar Fr 32-byte little-endian (public_inputs_bytes).
- Không --zkey: trusted setup ngẫu nhiên local (chỉ dev/hackathon).
- Có --zkey: proving key SnarkJS phải khớp wasm/r1cs (production-style).

1. Gọi register_verifier qua Sui CLI (ví dụ)

---

- vk_bytes phải là vector đầy đủ. Trong PTB có thể dùng literal hex Move x"..."
(không có tiền tố 0x trong chuỗi hex bên trong x"...").
  sui client ptb \
    --move-call "<PACKAGE_ID>::verifier::register_verifier" \
    "@<AdminCap>" \
    "@<VerifierRegistry>" \
    'x"<HEX_DÒNG_1_TỪ_cargo_run>"' \
    "@<sender>" \
    --gas-budget 100000000
- Chuỗi vk rất dài; nếu shell giới hạn, dùng cơ chế assign/file theo phiên bản
sui client ptb của bạn.

1. User cuối gửi gì lên frontend (submit_identity_proof)

---

Khớp contract zk_identity::pass::submit_identity_proof:

- policy_id: policy on-chain (đúng vk_id / issuer / claim đã cấu hình).
- nullifier: vector — nên khớp cách mã hóa nullifier trong public inputs
của circuit (thường 32 byte little-endian của field element), nhất quán với
phần nullifier trong public_inputs_bytes.
- proof_bytes: hex proof Ark compressed (dòng 2), tương thích
groth16::proof_points_from_bytes.
- public_inputs_bytes: hex public inputs (dòng 3), nối các Fr 32-byte LE,
tương thích groth16::public_proof_inputs_from_bytes.

Ràng buộc: proof phải được tạo với ĐÚNG verifying key đã register_verifier
(cùng setup / .zkey tương ứng). Sai VK hoặc sai public inputs → verify fail.

1. Tham chiếu code trong repo

---

- Contract verifier: zk_identity_contract/sources/verifier.move
- Submit + Groth16: zk_identity_contract/sources/pass.move
- Bridge Rust: sui_circom_bridge/ (lib + CLI)
- Binary mặc định đường dẫn zk: zk/Cargo.toml + zk/src/main.rs
- Frontend demo: zk-frontend/ (form proof + public inputs, policy, nullifier)

User cuối nộp gì lên frontend
Theo submit_identity_proof 59:69:zk_identity_contract/sources/pass.move và UI hiện tại:

Trường	Ý nghĩa
policy_id
Policy đã cấu hình on-chain (đúng vk_id / issuer / claim).
nullifier
vector<u8> — nên khớp cách mã hóa nullifier mà circuit dùng trong public inputs (thường 32 byte little-endian của field element, cùng giá trị với phần nullifier trong public_inputs_bytes).
proof_bytes
Hex proof Ark compressed (dòng 2 từ cargo run / sui_circom_bridge — đúng cho groth16::proof_points_from_bytes).
public_inputs_bytes
Hex public inputs (dòng 3 — nối các scalar Fr 32 byte LE, khớp groth16::public_proof_inputs_from_bytes).
Frontend đã có form dán proof và public inputs (hex); cần thêm nullifier và policy đúng chain. Proof phải được tạo cùng VK đã register_verifier (cùng .zkey/setup hoặc cùng trusted setup dev nếu bạn chỉ dùng local setup).