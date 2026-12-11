{
  config,
  lib,
  pkgs,
  hostPlatform,
  modulesPath ? null,
  ...
}:
# Replaces nixpkgs' nixos/modules/hardware/fw-fanctrl.nix: that module reads the
# package's default config.json with builtins.readFile at eval time (an IFD), which
# Lodestar's builder rejects (--option allow-import-from-derivation false). Same
# options, same systemd unit, same generated config file; the only change is that
# the default strategies are a Nix literal here instead of being read back out of
# the built package. Vendored from python3.13-fw-fanctrl-1.0.4's
# share/fw-fanctrl/config.json (the version olympus-lib's nixpkgs pin builds);
# re-diff against the package's own file if that version ever changes.
lib.optionalAttrs hostPlatform.isLinux (
  let
    cfg = config.hardware.fw-fanctrl;
    configFormat = pkgs.formats.json { };
  in
  {
    disabledModules = [ "${modulesPath}/hardware/fw-fanctrl.nix" ];

    options.hardware.fw-fanctrl = {
      enable = lib.mkEnableOption "the fw-fanctrl systemd service and install the needed packages";

      package = lib.mkPackageOption pkgs "fw-fanctrl" { };

      ectoolPackage = lib.mkPackageOption pkgs "fw-ectool" { };

      disableBatteryTempCheck = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = ''
          Disable checking battery temperature sensor
        '';
      };

      config = lib.mkOption {
        default = { };
        description = ''
          Additional config entries for the fw-fanctrl service (documentation: <https://github.com/TamtamHero/fw-fanctrl/blob/main/doc/configuration.md>)
        '';
        type = lib.types.submodule {
          freeformType = lib.types.attrsOf configFormat.type;
          options = {
            defaultStrategy = lib.mkOption {
              type = lib.types.str;
              default = "lazy";
              description = "Default strategy to use";
            };

            strategyOnDischarging = lib.mkOption {
              type = lib.types.str;
              default = "";
              description = "Default strategy on discharging";
            };

            strategies = lib.mkOption {
              default = { };
              description = ''
                Additional strategies which can be used by fw-fanctrl
              '';
              type = lib.types.attrsOf (
                lib.types.submodule {
                  options = {
                    fanSpeedUpdateFrequency = lib.mkOption {
                      type = lib.types.ints.unsigned;
                      default = 5;
                      description = "How often the fan speed should be updated in seconds";
                    };

                    movingAverageInterval = lib.mkOption {
                      type = lib.types.ints.unsigned;
                      default = 25;
                      description = "Interval (seconds) of the last temperatures to use to calculate the average temperature";
                    };

                    speedCurve = lib.mkOption {
                      default = [ ];
                      description = "How should the speed curve look like";
                      type = lib.types.listOf (
                        lib.types.submodule {
                          options = {
                            temp = lib.mkOption {
                              type = lib.types.int;
                              default = 0;
                              description = "Temperature in °C at which the fan speed should be changed";
                            };

                            speed = lib.mkOption {
                              type = lib.types.ints.between 0 100;
                              default = 0;
                              description = "Percent how fast the fan should run at";
                            };
                          };
                        }
                      );
                    };
                  };
                }
              );
            };
          };
        };
      };
    };

    config =
      let
        # nix store path, verbatim: python3.13-fw-fanctrl-1.0.4/share/fw-fanctrl/config.json
        upstreamDefaultConfig = {
          "$schema" = "./config.schema.json";
          defaultStrategy = "lazy";
          strategyOnDischarging = "";
          strategies = {
            laziest = {
              fanSpeedUpdateFrequency = 5;
              movingAverageInterval = 40;
              speedCurve = [
                {
                  temp = 0;
                  speed = 0;
                }
                {
                  temp = 45;
                  speed = 0;
                }
                {
                  temp = 65;
                  speed = 25;
                }
                {
                  temp = 70;
                  speed = 35;
                }
                {
                  temp = 75;
                  speed = 50;
                }
                {
                  temp = 85;
                  speed = 100;
                }
              ];
            };
            lazy = {
              fanSpeedUpdateFrequency = 5;
              movingAverageInterval = 30;
              speedCurve = [
                {
                  temp = 0;
                  speed = 15;
                }
                {
                  temp = 50;
                  speed = 15;
                }
                {
                  temp = 65;
                  speed = 25;
                }
                {
                  temp = 70;
                  speed = 35;
                }
                {
                  temp = 75;
                  speed = 50;
                }
                {
                  temp = 85;
                  speed = 100;
                }
              ];
            };
            medium = {
              fanSpeedUpdateFrequency = 5;
              movingAverageInterval = 30;
              speedCurve = [
                {
                  temp = 0;
                  speed = 15;
                }
                {
                  temp = 40;
                  speed = 15;
                }
                {
                  temp = 60;
                  speed = 30;
                }
                {
                  temp = 70;
                  speed = 40;
                }
                {
                  temp = 75;
                  speed = 80;
                }
                {
                  temp = 85;
                  speed = 100;
                }
              ];
            };
            agile = {
              fanSpeedUpdateFrequency = 3;
              movingAverageInterval = 15;
              speedCurve = [
                {
                  temp = 0;
                  speed = 15;
                }
                {
                  temp = 40;
                  speed = 15;
                }
                {
                  temp = 60;
                  speed = 30;
                }
                {
                  temp = 70;
                  speed = 40;
                }
                {
                  temp = 75;
                  speed = 80;
                }
                {
                  temp = 85;
                  speed = 100;
                }
              ];
            };
            "very-agile" = {
              fanSpeedUpdateFrequency = 2;
              movingAverageInterval = 5;
              speedCurve = [
                {
                  temp = 0;
                  speed = 15;
                }
                {
                  temp = 40;
                  speed = 15;
                }
                {
                  temp = 60;
                  speed = 30;
                }
                {
                  temp = 70;
                  speed = 40;
                }
                {
                  temp = 75;
                  speed = 80;
                }
                {
                  temp = 85;
                  speed = 100;
                }
              ];
            };
            deaf = {
              fanSpeedUpdateFrequency = 2;
              movingAverageInterval = 5;
              speedCurve = [
                {
                  temp = 0;
                  speed = 20;
                }
                {
                  temp = 40;
                  speed = 30;
                }
                {
                  temp = 50;
                  speed = 50;
                }
                {
                  temp = 60;
                  speed = 100;
                }
              ];
            };
            aeolus = {
              fanSpeedUpdateFrequency = 2;
              movingAverageInterval = 5;
              speedCurve = [
                {
                  temp = 0;
                  speed = 20;
                }
                {
                  temp = 40;
                  speed = 50;
                }
                {
                  temp = 65;
                  speed = 100;
                }
              ];
            };
          };
        };
        finalConfig = lib.attrsets.recursiveUpdate upstreamDefaultConfig cfg.config;
        configFile = configFormat.generate "custom.json" finalConfig;
      in
      lib.mkIf cfg.enable {
        environment.systemPackages = [
          cfg.package
          cfg.ectoolPackage
        ];

        systemd.services.fw-fanctrl = {
          description = "Framework Fan Controller";
          after = [ "multi-user.target" ];
          serviceConfig = {
            Type = "simple";
            Restart = "always";
            ExecStart = "${lib.getExe cfg.package} --output-format JSON run --config ${configFile} --silent ${lib.optionalString cfg.disableBatteryTempCheck "--no-battery-sensors"}";
            ExecStopPost = "${lib.getExe cfg.ectoolPackage} autofanctrl";
          };
          wantedBy = [ "multi-user.target" ];
        };

        environment.etc."systemd/system-sleep/fw-fanctrl-suspend.sh".source =
          "${cfg.package}/share/fw-fanctrl/fw-fanctrl-suspend";
      };
  }
)
