class TrustpinCli < Formula
  desc "TrustPin CLI for certificate pinning management"
  homepage "https://trustpin.cloud"
  version "9.1.0"

  if OS.mac?
    if Hardware::CPU.intel?
      url "https://github.com/trustpin-cloud/homebrew-trustpin/releases/download/v9.1.0/trustpin-cli-macos-x64"
      sha256 "6cc015c6c2fe79175416adbafdef0bf54cc4d3ac649a8008d37008e0829aed75"
    elsif Hardware::CPU.arm?
      url "https://github.com/trustpin-cloud/homebrew-trustpin/releases/download/v9.1.0/trustpin-cli-macos-arm64"
      sha256 "24667238b58cb802f41542bf30b44b987d5435410abc70415d915e399ef586d6"
    end
  elsif OS.linux?
    if Hardware::CPU.intel?
      url "https://github.com/trustpin-cloud/homebrew-trustpin/releases/download/v9.1.0/trustpin-cli-linux-x64"
      sha256 "d4244fb5353b7c143f6aeac6623bed24ed1b9dc7511f7f14954eb6e5f4f40303"
    elsif Hardware::CPU.arm?
      url "https://github.com/trustpin-cloud/homebrew-trustpin/releases/download/v9.1.0/trustpin-cli-linux-arm64"
      sha256 "88621c921cd59a6a8a421d099bb0a568a4adc63d0ef86fd2dcd3ff331e5cf065"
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
