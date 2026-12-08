class TrustpinCli < Formula
  desc "TrustPin CLI for certificate pinning management"
  homepage "https://trustpin.cloud"
  version "8.0.1"

  if OS.mac?
    if Hardware::CPU.intel?
      url "https://github.com/trustpin-cloud/homebrew-trustpin-cli/releases/download/v8.0.1/trustpin-cli-macos-x64"
      sha256 "3b9c9004c1b0f67c74d2c68019c66861c769e574caaa502c999c04891d810efc"
    elsif Hardware::CPU.arm?
      url "https://github.com/trustpin-cloud/homebrew-trustpin-cli/releases/download/v8.0.1/trustpin-cli-macos-arm64"
      sha256 "8bb248d8b6fc0b0b5e9fd1041ec6d4a27fbe3074eff96d1ab7f11543a3e48052"
    end
  elsif OS.linux?
    if Hardware::CPU.intel?
      url "https://github.com/trustpin-cloud/homebrew-trustpin-cli/releases/download/v8.0.1/trustpin-cli-linux-x64"
      sha256 "b29e26e4d71fcb0f1cf7a1c73b61eac5c74d42bd4b235aa3ea9a0ddd99b7ab57"
    elsif Hardware::CPU.arm?
      url "https://github.com/trustpin-cloud/homebrew-trustpin-cli/releases/download/v8.0.1/trustpin-cli-linux-arm64"
      sha256 "7590aef48b465c75897c64c816a5a4384249eb2411ba053130786dea66de407a"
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
