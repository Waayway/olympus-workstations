{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  wrapGAppsHook3,
  binutils,
  gtk3,
  webkitgtk_4_1,
  libsoup_3,
  glib-networking,
  _7zz,
  pciutils,
  xdg-utils,
}:
# OptiTux: GUI that installs OptiScaler into games (Steam, Heroic, Lutris) on Linux.
# Not in nixpkgs. Upstream's Tauri build is repackaged from the release .deb, like
# their own PKGBUILD does; building from source would need the npm frontend and a
# git Cargo dependency for no gain.
stdenv.mkDerivation rec {
  pname = "optitux";
  version = "0.1.1";

  src = fetchurl {
    url = "https://github.com/Spexxl/OptiTux/releases/download/v${version}/OptiTux_${version}_amd64.deb";
    hash = "sha256-yXGpoiZPaW6A36s0gm2MXwFTzEc8LQNK2R4scDVMClk=";
  };

  nativeBuildInputs = [
    autoPatchelfHook
    wrapGAppsHook3
    binutils
  ];

  buildInputs = [
    gtk3
    webkitgtk_4_1
    libsoup_3
    glib-networking
  ];

  unpackPhase = ''
    ar x $src
    tar xf data.tar.*
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p $out
    cp -r usr/* $out/
    # Upstream installs a 256x256@2 folder; hicolor calls it 256x256@2x.
    if [ -d $out/share/icons/hicolor/256x256@2 ]; then
      mv $out/share/icons/hicolor/256x256@2 $out/share/icons/hicolor/256x256@2x
    fi
    runHook postInstall
  '';

  # 7zz unpacks OptiScaler's .7z releases (faster than the built-in fallback), lspci
  # tells GPU generations apart, xdg-open opens game folders and links.
  preFixup = ''
    gappsWrapperArgs+=(--prefix PATH : ${
      lib.makeBinPath [
        _7zz
        pciutils
        xdg-utils
      ]
    })
  '';

  meta = {
    description = "Manage OptiScaler installations across a Linux game library";
    homepage = "https://github.com/Spexxl/OptiTux";
    # The PKGBUILD says MIT; the repo has no license file.
    license = lib.licenses.mit;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "optitux_gui";
  };
}
