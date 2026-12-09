class TrustpinCli < Formula
  desc "TrustPin CLI for certificate pinning management"
  homepage "https://trustpin.cloud"
  version "8.0.3"

  if OS.mac?
    if Hardware::CPU.intel?
      url "https://github.com/trustpin-cloud/homebrew-trustpin-cli/releases/download/v8.0.3/trustpin-cli-macos-x64"
      sha256 "1362b2a2cbb09b761e8dbd66d39f6699562b8d1da10c2d35028f32222bb6bfbc"
    elsif Hardware::CPU.arm?
      url "https://github.com/trustpin-cloud/homebrew-trustpin-cli/releases/download/v8.0.3/trustpin-cli-macos-arm64"
      sha256 "1c542c896507d353cf64b9ab61930c110df501c85734e20f4c627af7c86aceda"
    end
  elsif OS.linux?
    if Hardware::CPU.intel?
      url "https://github.com/trustpin-cloud/homebrew-trustpin-cli/releases/download/v8.0.3/trustpin-cli-linux-x64"
      sha256 "bacb508ebd32bb7bad7707d8b78c608cf3f2e5241eff61e1eb50be2040f5ad67"
    elsif Hardware::CPU.arm?
      url "https://github.com/trustpin-cloud/homebrew-trustpin-cli/releases/download/v8.0.3/trustpin-cli-linux-arm64"
      sha256 "38fa66a9bb3f65b08fc5d68a9beb718adb04f90a5d30589658f75fc6146eaf23"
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
