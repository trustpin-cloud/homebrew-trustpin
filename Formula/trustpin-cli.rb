class TrustpinCli < Formula
  desc "TrustPin CLI for certificate pinning management"
  homepage "https://trustpin.cloud"
  version "9.0.0-rc.0"

  if OS.mac?
    if Hardware::CPU.intel?
      url "https://github.com/trustpin-cloud/homebrew-trustpin/releases/download/v9.0.0-rc.0/trustpin-cli-macos-x64"
      sha256 "609c3357f88467c0751e531a55e74e8ea2a58485fedd947f22cfd1cc5efb943c"
    elsif Hardware::CPU.arm?
      url "https://github.com/trustpin-cloud/homebrew-trustpin/releases/download/v9.0.0-rc.0/trustpin-cli-macos-arm64"
      sha256 "b5864e287825b8dba28a1eef3209db03588b1f56f87088546f61c88b62601b9b"
    end
  elsif OS.linux?
    if Hardware::CPU.intel?
      url "https://github.com/trustpin-cloud/homebrew-trustpin/releases/download/v9.0.0-rc.0/trustpin-cli-linux-x64"
      sha256 "d9947e2275f9a1a58f04db26717ae93f71e403f467fc9db4c419e07d850f00a0"
    elsif Hardware::CPU.arm?
      url "https://github.com/trustpin-cloud/homebrew-trustpin/releases/download/v9.0.0-rc.0/trustpin-cli-linux-arm64"
      sha256 "3f323fedb3ff3d7c174ce45d4736fa6f6bb345ade5f5c81ffe4c3dc0185463e8"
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
