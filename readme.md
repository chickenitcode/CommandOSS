# CommandOSS — ZK Identity trên Sui

Monorepo triển khai **lớp nhận dạng bằng chứng Groth16 (Circom → arkworks → Sui)** trên blockchain **Sui**: smart contract Move quản lý verifier/policy/issuer, bridge Rust sinh vk/proof/public inputs đúng định dạng `sui::groth16`, và frontend Next.js để kết nối ví và gửi `submit_identity_proof`.

---

## Mô tả dự án

### Thực trạng tiếp cận

Hiện nay, khi tham gia vào các phân khúc khác nhau của hệ sinh thái Blockchain như: các nền tảng gọi vốn, ứng dụng tài chính phi tập trung, tổ chức tự trị phi tập trung (DAO) hay danh sách ưu tiên sở hữu vật phẩm số (NFT Whitelist), người dùng đều bắt buộc phải thực hiện quy trình xác thực danh tính. Việc liên tục phải cung cấp và chia sẻ các thông tin cá nhân nhạy cảm cho từng nền tảng riêng biệt đã tạo ra những rào cản đáng kể.

### Thực trạng và rủi ro

Quy trình xác thực truyền thống này đang bộc lộ nhiều hạn chế nghiêm trọng về cả bảo mật lẫn trải nghiệm:

**Đối với người dùng cuối:**

- **Rủi ro bảo mật thông tin:** Người dùng đối mặt với nguy cơ rò rỉ dữ liệu cá nhân khi không có công cụ kiểm chứng khả năng bảo mật thực tế của các hệ thống lưu trữ tập trung.
- **Trải nghiệm người dùng rời rạc:** Việc phải lặp lại quy trình xác thực cùng một thông tin cho nhiều nền tảng khác nhau gây ra sự phiền toái, làm đứt gãy trải nghiệm và giảm tỷ lệ chuyển đổi.

**Đối với các hệ thống và ứng dụng:**

- **Gánh nặng tuân thủ:** Các dApp phải tự thiết lập quy trình xử lý và tuân thủ các quy định pháp lý khắt khe về xác thực danh tính, gây tốn kém nguồn lực vận hành.
- **Chi phí vận hành và lưu trữ:** Khi quy mô người dùng mở rộng, chi phí cho việc lưu trữ, bảo vệ và quản lý cơ sở dữ liệu danh tính trở thành một bài toán lớn cho đội ngũ phát triển.

### Giải pháp

Chúng tôi đề xuất xây dựng một lớp danh tính sử dụng công nghệ **Zero-Knowledge Proofs (ZKP)**. Tại đây, người dùng chỉ cần thực hiện xác minh danh tính một lần duy nhất với đơn vị cấp phát (Issuer) để nhận chứng chỉ số (Credential).

Sau đó, người dùng có thể chứng minh các thuộc tính cá nhân (ví dụ: *"đã KYC"*, *"trên 18 tuổi"*, *"thuộc danh sách Whitelist"*) mà không cần tiết lộ bất kỳ dữ liệu nhạy cảm nào. Điều này đảm bảo quyền riêng tư tuyệt đối nhưng vẫn đáp ứng đầy đủ yêu cầu xác thực.

Một câu hỏi tất yếu được đặt ra: *Nếu chỉ là xác thực, tại sao không sử dụng hệ thống Backend tập trung?*

Câu trả lời nằm ở **tính phi tập trung (Decentralization)** và **lòng tin (Trustless)**. Việc phụ thuộc vào một Backend tập trung duy nhất sẽ tạo ra rủi ro *"điểm yếu trung tâm"* (Single Point of Failure). Nếu hệ thống đó bị tấn công hoặc thao túng, toàn bộ dữ liệu và quyền xác thực sẽ bị thỏa hiệp. Blockchain đóng vai trò là một **sổ cái niềm tin chung**, nơi các bên không cần tin tưởng lẫn nhau nhưng vẫn có thể tin tưởng vào tính xác thực của dữ liệu đã được ghi nhận. Bên cạnh đó, lý do cốt lõi còn nằm ở bài toán về đối tượng khách hàng mà ZeroTrace hướng đến sẽ được trình bày trong các mục sau.

---

## Tech stack

| Lớp | Công nghệ |
|-----|-----------|
| **Blockchain** | [Sui](https://sui.io/), Move (`zk_identity_contract`) |
| **ZK Circuit** | Circom, circomlib, Groth16 (BN254) |
| **Proof bridge** | Rust 1.88, arkworks (`ark-groth16`, `ark-circom`, `ark-bn254`) — `sui_circom_bridge` / `zk` |
| **Frontend** | Next.js 16, React 19, TypeScript, Tailwind CSS 4 |
| **Wallet / Sui SDK** | `@mysten/dapp-kit`, `@mysten/sui`, TanStack Query |
| **Tooling** | Node.js 20+, Sui CLI, Circom, Cargo / rustup |

---

## Tổng quan luồng

1. **Circuit** (`zk/circuits/identity.circom`) được biên dịch bằng Circom → R1CS + WASM.
2. **Bridge Rust** (`sui_circom_bridge`, được gọi qua `zk`) tạo **verifying key**, **proof** và **public inputs** dưới dạng hex tương thích Groth16 trên Sui.
3. **Admin** đăng ký verifying key on-chain (`register_verifier`), cấu hình policy/issuer qua các module Move tương ứng.
4. **Người dùng** gửi proof qua **frontend** (hoặc Sui CLI) → contract xác minh và có thể mint **IdentityPass**, ghi nhận nullifier để chống dùng lại.

Chi tiết lỗi thường gặp (VK sai format, cách gọi PTB, mapping byte proof/public inputs) nằm trong **[zk/readme.md](zk/readme.md)**.

---

## Cấu trúc thư mục

| Thư mục | Vai trò |
|--------|---------|
| **`zk/`** | Circuit Circom, input witness, binary `zk_identity_materials` / `proofer` — wrapper mặc định gọi `sui_circom_bridge` để in 3 dòng hex (VK, proof, public inputs). |
| **`sui_circom_bridge/`** | Thư viện + CLI: `--wasm`, `--r1cs`, `--input`, tùy chọn `--zkey` (SnarkJS khớp R1CS). |
| **`zk_identity_contract/`** | Package Move `zk_identity`: registry admin/issuer, verifier registry, policy, `submit_identity_proof`, `IdentityPass`, `NullifierBook`. |
| **`zk-frontend/`** | Next.js + `@mysten/dapp-kit`: ví Sui, chọn policy, form proof/nullifier/public inputs, submit giao dịch. |

Ở gốc repo có **`rust-toolchain.toml`** (Rust **1.88.0**) — cần thiết cho `ark-circom` / wasmer; xem comment trong file và [zk/readme.md](zk/readme.md).

---

## Yêu cầu môi trường

- **Rust** — `rustup`; toolchain repo cố định **1.88.0** (tự áp dụng khi chạy `cargo` trong `zk/` hoặc `sui_circom_bridge/`).
- **Circom** — để biên dịch `circuits/identity.circom` (R1CS, WASM).
- **Node.js 20+** — cho `zk-frontend` và script npm ở gốc.
- **Sui CLI** — build/publish Move, gọi PTB (`register_verifier`, v.v.).

---

## Sau khi clone hoặc sau khi dọn build (local)

Repo dùng **`.gitignore`** ở gốc: không theo dõi **`zk/target/`**, **`zk-frontend/.next/`**, **`node_modules/`**, **`zk/build/`** (artifact Circom — tạo lại trên máy). Vì vậy sau khi `git clone` hoặc sau khi xóa các thư mục đó, cần **cài lại / biên dịch lại** theo thứ tự sau.

1. **Frontend (bắt buộc để chạy UI)**  
   ```bash
   cd zk-frontend
   npm install
   npm run dev
   ```  
   Hoặc từ gốc repo: `npm run dev` (script gọi dev trong `zk-frontend`; vẫn cần đã `npm install` trong `zk-frontend` ít nhất một lần).

2. **Artifact Circom trong `zk/build/`** — nếu thư mục chưa có hoặc trống:  
   ```bash
   cd zk
   circom circuits/identity.circom --r1cs --wasm --sym -o build
   ```

3. **Rust / bridge (sinh VK, proof, public inputs)** — lần đầu hoặc sau khi xóa `target/`:  
   ```bash
   cd zk
   cargo build --release
   # hoặc trực tiếp: cargo run --release
   # (sau khi đã có build/identity_js/identity.wasm và build/identity.r1cs)
   ```

4. **Smart contract** — khi cần build Move: `cd zk_identity_contract && sui move build`.

Tóm lại: **`npm install` trong `zk-frontend`**, **`cargo build`/`cargo run` trong `zk`** (và **`circom`** tới `zk/build/` nếu chưa có), rồi mới chạy như mục **Bắt đầu nhanh** bên dưới.

---

## Bắt đầu nhanh

### 1. Biên dịch circuit và sinh hex (zk)

```bash
cd zk
circom circuits/identity.circom --r1cs --wasm --sym -o build
# Chỉnh witness: inputs/input.json
cargo run --release
```

Stdout: dòng 1 = VK hex, dòng 2 = proof, dòng 3 = public inputs — dùng cho đăng ký verifier và submit (xem [zk/readme.md](zk/readme.md)).

Bridge độc lập (đường dẫn tùy chỉnh):

```bash
cd sui_circom_bridge
cargo run --release -- --wasm … --r1cs … --input …
```

### 2. Smart contract (zk_identity_contract)

```bash
cd zk_identity_contract
sui move build
# Cấu hình addresses trong Move.toml trước khi publish môi trường thật
```

Module chính: `verifier`, `policy`, `registry`, `pass` (`submit_identity_proof`, …).

### 3. Frontend (zk-frontend)

```bash
cd zk-frontend
npm install
npm run dev
```

Hoặc từ **thư mục gốc** repo:

```bash
npm install   # nếu cần dependency gốc (circomlib, @mysten/sui.js)
npm run dev   # chạy dev server trong zk-frontend
```

Hướng dẫn chi tiết UI, cấu hình contract object ID, troubleshooting: **[zk-frontend/README.md](zk-frontend/README.md)**.

---

## Gói npm ở thư mục gốc

`package.json` gốc định nghĩa script `dev` / `build` / `start` chuyển tiếp sang `zk-frontend`, và có thể khai báo dependency dùng chung (ví dụ `circomlib`). Không thay thế `npm install` trong `zk-frontend` trừ khi bạn chủ đích dùng workspace hoặc cài dependency ở gốc.

---

## Tài liệu tham chiếu trong repo

| Nội dung | File |
|----------|------|
| VK, `register_verifier`, format byte proof/public inputs, Rust toolchain | [zk/readme.md](zk/readme.md) |
| Chạy frontend, cấu hình chain/object, FAQ | [zk-frontend/README.md](zk-frontend/README.md) |

---

## Tóm tắt kỹ thuật

- **Groth16 BN254** — proof phải khớp **đúng** verifying key đã đăng ký (cùng trusted setup / `.zkey` tương ứng).
- **Public inputs** — nối các scalar field **32 byte little-endian**, khớp `groth16::public_proof_inputs_from_bytes` trên Sui.
- Proof không `--zkey` dùng trusted setup ngẫu nhiên local — **chỉ phù hợp dev**; production nên dùng ceremony / `.zkey` nhất quán.

---

*Nếu bạn mở rộng dự án (CI, license, tên package publish), bổ sung trực tiếp các mục đó vào README này hoặc vào tài liệu từng submodule.*
