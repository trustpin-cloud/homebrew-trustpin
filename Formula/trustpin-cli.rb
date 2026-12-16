class TrustpinCli < Formula
  desc "TrustPin CLI for certificate pinning management"
  homepage "https://trustpin.cloud"
  version "9.2.0"

  if OS.mac?
    if Hardware::CPU.intel?
      url "https://github.com/trustpin-cloud/homebrew-trustpin/releases/download/v9.2.0/trustpin-cli-macos-x64"
      sha256 "ff8a917dadeb49ab2a846f3e630c8d4ddaa7f941bcb1e5f9285e5d079e718cc9"
    elsif Hardware::CPU.arm?
      url "https://github.com/trustpin-cloud/homebrew-trustpin/releases/download/v9.2.0/trustpin-cli-macos-arm64"
      sha256 "e88dce2cb72125ffba704fba9e1940aee561fe8632fec81fd10bf66f5f6b66b8"
    end
  elsif OS.linux?
    if Hardware::CPU.intel?
      url "https://github.com/trustpin-cloud/homebrew-trustpin/releases/download/v9.2.0/trustpin-cli-linux-x64"
      sha256 "e2393a91451b8d64a8281fa0f0c7ab7250bb3afdc5ac0fc08dc7644a2f6adc7e"
    elsif Hardware::CPU.arm?
      url "https://github.com/trustpin-cloud/homebrew-trustpin/releases/download/v9.2.0/trustpin-cli-linux-arm64"
      sha256 "121e54cc30c0aa037155fe866084f3a74b35a2712849d500aa39c991cf276838"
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
