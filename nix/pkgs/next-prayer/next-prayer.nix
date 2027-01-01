{ buildGoModule }:
buildGoModule rec {
  name = "next-prayer";
  version = "latest";

  vendorHash = "sha256-alSIGVVAEdcT9cobTVvZLUgPJcgPPiExHSTWd4fGS8s=";

  src = ./.;

  ldflags = [
    "-w"
    "-s"
    "-X=main.version=${version}"
  ];
}
