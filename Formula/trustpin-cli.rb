class TrustpinCli < Formula
  desc "TrustPin CLI for certificate pinning management"
  homepage "https://trustpin.cloud"
  version "7.3.0"

  if OS.mac?
    if Hardware::CPU.intel?
      url "https://github.com/trustpin-cloud/homebrew-trustpin-cli/releases/download/v7.3.0/trustpin-cli-macos-x64"
      sha256 "bd45f06c1d005c7c2e61b749f7e28d70061f0478d0bc6b76ecdc510f57417c37"
    elsif Hardware::CPU.arm?
      url "https://github.com/trustpin-cloud/homebrew-trustpin-cli/releases/download/v7.3.0/trustpin-cli-macos-arm64"
      sha256 "277f28a6b622041c8a7e6f7108d4b5f21e663263e422b23eb745dcdbbeb75d4c"
    end
  elsif OS.linux?
    if Hardware::CPU.intel?
      url "https://github.com/trustpin-cloud/homebrew-trustpin-cli/releases/download/v7.3.0/trustpin-cli-linux-x64"
      sha256 "118ae2828297fb50f2baee83f4ac4690b96bf72b928ed240edbdc33028283ede"
    elsif Hardware::CPU.arm?
      url "https://github.com/trustpin-cloud/homebrew-trustpin-cli/releases/download/v7.3.0/trustpin-cli-linux-arm64"
      sha256 "5f8754bc30c0450e92ea041073466485d894ceca10b92da13be50d0574c232fb"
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
