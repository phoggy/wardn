class Wardn < Formula
  desc "Now part of valt: shows the valt command for a wardn command"
  homepage "https://github.com/phoggy/wardn"
  url "{URL}"
  sha256 "{SHA256}"
  license "GPL-3.0-only"

{DEPENDS_ON}

  def install
    bin.install "bin/wardn"
    (share/"wardn").install "rayvn.pkg"
  end

  test do
    system "#{bin}/wardn", "--version"
  end
end
