class TrustpinCli < Formula
  desc "TrustPin CLI for certificate pinning management"
  homepage "https://trustpin.cloud"
  version "9.0.0"

  if OS.mac?
    if Hardware::CPU.intel?
      url "https://github.com/trustpin-cloud/homebrew-trustpin/releases/download/v9.0.0/trustpin-cli-macos-x64"
      sha256 "2b072331b6f2223d7a2fb05967f225f95580198116697c9e445bce75b5480a17"
    elsif Hardware::CPU.arm?
      url "https://github.com/trustpin-cloud/homebrew-trustpin/releases/download/v9.0.0/trustpin-cli-macos-arm64"
      sha256 "3d3659ebe97a8e8ea25a57e5bb16201bce969c048bebd583274df7d1e1e51466"
    end
  elsif OS.linux?
    if Hardware::CPU.intel?
      url "https://github.com/trustpin-cloud/homebrew-trustpin/releases/download/v9.0.0/trustpin-cli-linux-x64"
      sha256 "dd653c0471003f8d8d27e4252fede499705b0be66744807ab154563363a47a33"
    elsif Hardware::CPU.arm?
      url "https://github.com/trustpin-cloud/homebrew-trustpin/releases/download/v9.0.0/trustpin-cli-linux-arm64"
      sha256 "7583055bb91d31e14881936b4ad95e487db927990f279f28e50f9a92f3d1486f"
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
