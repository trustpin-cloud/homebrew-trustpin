class TrustpinCli < Formula
  desc "TrustPin CLI for certificate pinning management"
  homepage "https://trustpin.cloud"
  version "8.0.2"

  if OS.mac?
    if Hardware::CPU.intel?
      url "https://github.com/trustpin-cloud/homebrew-trustpin-cli/releases/download/v8.0.2/trustpin-cli-macos-x64"
      sha256 "ce5c6d54efad1c7d27fff9e8743491c740baf46b3ca08b1d4f4c7e28b9e10fdc"
    elsif Hardware::CPU.arm?
      url "https://github.com/trustpin-cloud/homebrew-trustpin-cli/releases/download/v8.0.2/trustpin-cli-macos-arm64"
      sha256 "9c7c63940ee4cb391df8e35b53a97cfa01e8b45e58ebe5b6f1201829312c983a"
    end
  elsif OS.linux?
    if Hardware::CPU.intel?
      url "https://github.com/trustpin-cloud/homebrew-trustpin-cli/releases/download/v8.0.2/trustpin-cli-linux-x64"
      sha256 "80dfcf36c7015fade2c66a83702a243eb49da7af35b0d14425542d7749815e81"
    elsif Hardware::CPU.arm?
      url "https://github.com/trustpin-cloud/homebrew-trustpin-cli/releases/download/v8.0.2/trustpin-cli-linux-arm64"
      sha256 "a77f123679d9705869d8aa49b8f1a4aa0d753ae57faf9612dfb8c6ee44682af8"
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
