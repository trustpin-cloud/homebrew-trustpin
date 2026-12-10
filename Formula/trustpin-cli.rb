class TrustpinCli < Formula
  desc "TrustPin CLI for certificate pinning management"
  homepage "https://trustpin.cloud"
  version "8.0.4"

  if OS.mac?
    if Hardware::CPU.intel?
      url "https://github.com/trustpin-cloud/homebrew-trustpin/releases/download/v8.0.4/trustpin-cli-macos-x64"
      sha256 "84542d1c4a98bc9c417ff57593da048d7e13af71f03f79486663bcbb6e898f30"
    elsif Hardware::CPU.arm?
      url "https://github.com/trustpin-cloud/homebrew-trustpin/releases/download/v8.0.4/trustpin-cli-macos-arm64"
      sha256 "16db9acdc6c770bb4b540491dd9ee713478180aae30e5eaf6c694836a00dfd5e"
    end
  elsif OS.linux?
    if Hardware::CPU.intel?
      url "https://github.com/trustpin-cloud/homebrew-trustpin/releases/download/v8.0.4/trustpin-cli-linux-x64"
      sha256 "facdc5cf46ba1ca610e019eefc3afe72ecdf3661f7d0285dbc383e815308ae0c"
    elsif Hardware::CPU.arm?
      url "https://github.com/trustpin-cloud/homebrew-trustpin/releases/download/v8.0.4/trustpin-cli-linux-arm64"
      sha256 "5b07559accec1dc5b4168cf366f3ad98a722043d82edfb9c43089f99e2657a71"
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
