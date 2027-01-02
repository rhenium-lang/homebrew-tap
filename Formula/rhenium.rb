# SPDX-License-Identifier: Apache-2.0 OR MIT
# Copyright (c) 2026-2027 Stanislav Pidhorskyi and Rhenium contributors
class Rhenium < Formula
  desc "Statically verified systems language for C and C++ libraries"
  homepage "https://rhenium-lang.org"
  license any_of: ["Apache-2.0", "MIT"]

  livecheck do
    url :stable
    strategy :github_latest
  end

  on_macos do
    depends_on arch: :arm64
    depends_on macos: :sequoia

    on_arm do
      url "https://github.com/rhenium-lang/rhenium/releases/download/v0.1.0/rhenium-0.1.0-macos-arm64.tar.xz"
      sha256 "ffc0fb79f192da5c991eca332aa86eb1f1a390fa823ce10d36cb46c16b499911"
    end

    on_intel do
      url "https://github.com/rhenium-lang/rhenium/releases/download/v0.1.0/rhenium-0.1.0-macos-arm64.tar.xz"
      sha256 "ffc0fb79f192da5c991eca332aa86eb1f1a390fa823ce10d36cb46c16b499911"
    end
  end

  on_linux do
    on_intel do
      url "https://github.com/rhenium-lang/rhenium/releases/download/v0.1.0/rhenium-0.1.0-linux-x86_64.tar.xz"
      sha256 "49e876095b0d74f3bef264c0bdce900e023ec1f1fb3ae2d68b38f09c442e9f7d"
    end

    on_arm do
      url "https://github.com/rhenium-lang/rhenium/releases/download/v0.1.0/rhenium-0.1.0-linux-aarch64.tar.xz"
      sha256 "f7f32aadd4d8ce72ede007787152fc73fa90604a983dc6c6c74abf567a16516b"
    end
  end

  def install
    if OS.mac? && Hardware::CPU.intel?
      odie <<~EOS
        Prebuilt macOS binaries require Apple Silicon (arm64).
        On Intel Macs, build from source instead:
          https://github.com/rhenium-lang/rhenium/blob/main/docs/building.md
      EOS
    end

    %w[
      rheniumc
      rhenium-fmt
      rhenium-lsp
      rhenium-verify-cert
      rhenium-doc
      rhenium-c-import
    ].each do |tool|
      bin.install "bin/#{tool}"
    end

    doc_files = Dir["share/doc/rhenium/*"]
    if doc_files.any?
      doc.install doc_files
    else
      %w[
        LICENSE-APACHE
        LICENSE-MIT
        THIRD_PARTY_NOTICES.md
        GOVERNANCE.md
        README.md
      ].each do |file|
        doc.install file if (buildpath/file).exist?
      end
    end

    share_files = Dir["share/rhenium/*"]
    pkgshare.install share_files if share_files.any?
    pkgshare.install "std" if (buildpath/"std").directory? && !(pkgshare/"std").exist?
    pkgshare.install "examples" if (buildpath/"examples").directory? && !(pkgshare/"examples").exist?

    lib_files = Dir["lib/rhenium/*"]
    (lib/"rhenium").install lib_files if lib_files.any?
  end

  def caveats
    <<~EOS
      `rheniumc --check` and `--emit-obj` are self-contained (static LLVM and built-in SMT solver).
      Linking native executables (`rheniumc file.rhn -o out`) uses the system C compiler
      (Xcode Command Line Tools on macOS).
      `rhenium-c-import` loads `libclang` lazily from Xcode Command Line Tools, Homebrew `llvm`,
      or `RHENIUM_LIBCLANG`.
    EOS
  end

  test do
    assert_match "rheniumc #{version}", shell_output("#{bin}/rheniumc --version")

    (testpath/"safe_add.rhn").write <<~RHENIUM
      module homebrew_test;
      u64 safe_add(u64 a, u64 b)
      requires a <= 1000
      requires b <= 1000
      ensures result == a + b
      {
          return a + b;
      }

      i32 main() {
          assert safe_add(20, 22) == 42;
          return 0;
      }
    RHENIUM

    system bin/"rhenium-fmt", "--check", testpath/"safe_add.rhn"
    system bin/"rheniumc", "--check",
           "--emit-certificate=#{testpath}/safe_add.rhcert",
           testpath/"safe_add.rhn"
    assert_path_exists testpath/"safe_add.rhcert"
    system bin/"rhenium-verify-cert", testpath/"safe_add.rhcert"
    system bin/"rheniumc", "-O2",
           "--emit-obj=#{testpath}/safe_add.o",
           testpath/"safe_add.rhn"
    assert_path_exists testpath/"safe_add.o"
    if (pkgshare/"std/ifaces/std.fmt.rhi").exist?
      (testpath/"std_smoke.rhn").write <<~RHENIUM
        module homebrew_std_smoke;
        import std.fmt;

        pub u64 parse_or_zero(const u8[] s) {
            match fmt.parse_u64(s) {
                .ok(v) => {
                    return v;
                }
                .err(_) => {
                    return 0;
                }
            }
        }
      RHENIUM
      system bin/"rheniumc", "--check", testpath/"std_smoke.rhn"
    end
    assert_predicate bin/"rhenium-lsp", :executable?
    assert_predicate bin/"rhenium-doc", :executable?
    assert_path_exists doc/"THIRD_PARTY_NOTICES.md"
    assert_match "Usage: rhenium-c-import", shell_output("#{bin}/rhenium-c-import --help")
  end
end
