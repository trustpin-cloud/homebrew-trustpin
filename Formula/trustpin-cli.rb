class TrustpinCli < Formula
  desc "TrustPin CLI for certificate pinning management"
  homepage "https://trustpin.cloud"
  version "8.0.0"

  if OS.mac?
    if Hardware::CPU.intel?
      url "https://github.com/trustpin-cloud/homebrew-trustpin-cli/releases/download/v8.0.0/trustpin-cli-macos-x64"
      sha256 "179329ecc8b220e0be868762a93f63b68920618f523c8803c93c1d68d79dad3c"
    elsif Hardware::CPU.arm?
      url "https://github.com/trustpin-cloud/homebrew-trustpin-cli/releases/download/v8.0.0/trustpin-cli-macos-arm64"
      sha256 "a4632be9ee5fe3d5d5363a71fe2afc08d485cdef8bfa9032cef5354f646220b5"
    end
  elsif OS.linux?
    if Hardware::CPU.intel?
      url "https://github.com/trustpin-cloud/homebrew-trustpin-cli/releases/download/v8.0.0/trustpin-cli-linux-x64"
      sha256 "8b97129211391dd107a54de8a1a0f36be77ac6dbe46c4d398f3b97936d677355"
    elsif Hardware::CPU.arm?
      url "https://github.com/trustpin-cloud/homebrew-trustpin-cli/releases/download/v8.0.0/trustpin-cli-linux-arm64"
      sha256 "b4c264b3e7b618687bfec2310435ce8fbdc2c3c8161310aeec8eaf93e7516d16"
    end
  end

  def install
    os = OS.mac? ? "macos" : "linux"
    arch = Hardware::CPU.intel? ? "x64" : "arm64"
    binary_name = "trustpin-cli-#{os}-#{arch}"

    # Ensure the binary has execute permissions
    chmod 0755, binary_name

    bin.install binary_name => "trustpin-cli"
  end

  test do
    system "#{bin}/trustpin-cli", "--version"
  end
end
