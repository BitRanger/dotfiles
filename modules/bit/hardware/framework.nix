{ inputs, ... }:
{
  flake-file.inputs.nixos-hardware = {
    url = "github:NixOS/nixos-hardware/master";
    inputs.nixpkgs.follows = "nixpkgs";
  };
  bit.hardware.framework = { host, ... }: {
    nixos =
      { lib, pkgs, ... }:
      let
        powerModeScript = pkgs.writeShellApplication {
          name = "power-mode";
          runtimeInputs = with pkgs; [
            coreutils
            gawk
            gnugrep
            iw
            kdePackages.libkscreen
            kmod
            networkmanager
            power-profiles-daemon
          ];
          text = ''
                        BAT_PATH="/sys/class/power_supply/BAT1"
                        NO_TURBO_PATH="/sys/devices/system/cpu/intel_pstate/no_turbo"
                        WIFI_IF="wlp0s20f3"
                        DISABLE_11BE_PATH="/sys/module/iwlwifi/parameters/disable_11be"
                        DISPLAY_OUT="eDP-1"
                        DISPLAY_RES="2880x1920"

                        as_root() {
                          if [ "$(id -u)" -eq 0 ]; then
                            "$@"
                          else
                            /run/wrappers/bin/sudo "$@"
                          fi
                        }

                        set_no_turbo() {
                          local val="$1"
                          if [ "$no_sudo" -eq 1 ] && [ "$(id -u)" -ne 0 ]; then
                            echo "Turbo     : skipping no_turbo=$val (--no-sudo)"
                            return 0
                          fi
                          printf '%s\n' "$val" | as_root tee "$NO_TURBO_PATH" > /dev/null
                        }

                        active_wifi_conn() {
                          nmcli -t -f NAME,TYPE connection show --active 2>/dev/null \
                            | awk -F: '$2=="802-11-wireless"{print $1; exit}'
                        }

                        set_wifi_band() {
                          local target="$1"
                          local conn cur_band
                          conn="$(active_wifi_conn || true)"
                          if [ -z "$conn" ]; then
                            echo "Wi-Fi: no active wireless connection to modify"
                            return 0
                          fi
                          cur_band="$(nmcli -g 802-11-wireless.band connection show "$conn" 2>/dev/null || true)"
                          if [ "$target" = "5g" ]; then
                            if [ "$cur_band" = "a" ]; then
                              echo "Wi-Fi ($conn): already on 5 GHz (band a)"
                              return 0
                            fi
                            nmcli connection modify "$conn" 802-11-wireless.band a
                            nmcli connection up "$conn" > /dev/null
                            echo "Wi-Fi ($conn): pinned to 5 GHz (band a)"
                          else
                            if [ -z "$cur_band" ]; then
                              echo "Wi-Fi ($conn): already on auto / multi-band MLO"
                              return 0
                            fi
                            nmcli connection modify "$conn" 802-11-wireless.band ""
                            nmcli connection up "$conn" > /dev/null
                            echo "Wi-Fi ($conn): restored auto / multi-band MLO"
                          fi
                        }

                        reload_wifi_11be() {
                          local disable="$1"
                          if [ "$no_sudo" -eq 1 ] && [ "$(id -u)" -ne 0 ]; then
                            echo "Wi-Fi: skipping module reload (--no-sudo)"
                            return 0
                          fi
                          as_root modprobe -r iwlmld iwlwifi
                          as_root modprobe iwlwifi "disable_11be=$disable"
                          if [ "$disable" -eq 1 ]; then
                            echo "Wi-Fi driver reloaded with disable_11be=1 (Wi-Fi 7 MLO disabled)"
                          else
                            echo "Wi-Fi driver reloaded with disable_11be=0 (Wi-Fi 7 MLO enabled)"
                          fi
                        }

                        set_refresh() {
                          local hz="$1"
                          if kscreen-doctor "output.''${DISPLAY_OUT}.mode.''${DISPLAY_RES}@''${hz}" >/dev/null 2>&1; then
                            echo "Display   : ''${DISPLAY_OUT} set to ''${DISPLAY_RES}@''${hz}Hz"
                          else
                            echo "Display   : failed to set ''${DISPLAY_OUT} to ''${hz}Hz (no active KDE Wayland session?)" >&2
                          fi
                        }

                        current_refresh() {
                          kscreen-doctor -o 2>/dev/null \
                            | awk -v out="$DISPLAY_OUT" '
                                { gsub(/\033\[[0-9;]*m/, "") }
                                $0 ~ ("Output: [0-9]+ " out " ") { found=1; next }
                                found && /^Output:/ { found=0 }
                                found && /Modes:/ {
                                  for (i=1; i<=NF; i++) {
                                    if ($i ~ /\*$/) {
                                      sub(/^[0-9]+:/, "", $i)
                                      sub(/\*$/, "", $i)
                                      print $i
                                      exit
                                    }
                                  }
                                }
                              ' || true
                        }

                        read_watts() {
                          if [ -r "$BAT_PATH/voltage_now" ] && [ -r "$BAT_PATH/current_now" ]; then
                            local v c status
                            v="$(cat "$BAT_PATH/voltage_now")"
                            c="$(cat "$BAT_PATH/current_now")"
                            status="$(cat "$BAT_PATH/status" 2>/dev/null || echo unknown)"
                            awk -v v="$v" -v c="$c" -v s="$status" \
                              'BEGIN { printf "%.2f W (%.2f V, %.3f A, %s)", (v*c)/1e12, v/1e6, c/1e6, s }'
                          else
                            echo "n/a"
                          fi
                        }

                        format_eta() {
                          local bat_status="$1"
                          local current_ua="$2"
                          if [ ! -r "$BAT_PATH/charge_now" ] || [ ! -r "$BAT_PATH/charge_full" ]; then
                            echo "n/a"
                            return
                          fi
                          local cnow cfull
                          cnow="$(cat "$BAT_PATH/charge_now")"
                          cfull="$(cat "$BAT_PATH/charge_full")"
                          awk -v st="$bat_status" -v cn="$cnow" -v cf="$cfull" -v cur="$current_ua" '
                            BEGIN {
                              if (st == "Discharging" && cur > 0) {
                                mins = int((cn / cur) * 60 + 0.5)
                                printf "%dh %02dm remaining", int(mins / 60), mins % 60
                              } else if (st == "Charging" && cur > 0 && cf > cn) {
                                mins = int(((cf - cn) / cur) * 60 + 0.5)
                                printf "%dh %02dm to full", int(mins / 60), mins % 60
                              } else if (st == "Full") {
                                print "Full"
                              } else {
                                print "n/a (" st ")"
                              }
                            }'
                        }

                        show_status() {
                          local samples="''${1:-1}"
                          local profile turbo epp plat gov status bat_status conn band ps d11be links link_count
                          profile="$(powerprofilesctl get 2>/dev/null || echo unknown)"
                          turbo="$(cat "$NO_TURBO_PATH" 2>/dev/null || echo n/a)"
                          gov="$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null || echo n/a)"
                          epp="$(cat /sys/devices/system/cpu/cpu0/cpufreq/energy_performance_preference 2>/dev/null || echo n/a)"
                          plat="$(cat /sys/firmware/acpi/platform_profile 2>/dev/null || echo n/a)"
                          status="$(cat "$BAT_PATH/capacity" 2>/dev/null || echo n/a)"
                          bat_status="$(cat "$BAT_PATH/status" 2>/dev/null || echo unknown)"

                          conn="$(active_wifi_conn || true)"
                          if [ -n "$conn" ]; then
                            band="$(nmcli -g 802-11-wireless.band connection show "$conn" 2>/dev/null || echo auto)"
                            [ -z "$band" ] && band="auto (MLO)"
                          else
                            conn="disconnected"
                            band="n/a"
                          fi
                          ps="$(iw dev "$WIFI_IF" get power_save 2>/dev/null | awk '{print $NF}' || echo n/a)"
                          d11be="$(cat "$DISABLE_11BE_PATH" 2>/dev/null || echo n/a)"
                          links="$(iw dev "$WIFI_IF" link 2>/dev/null | awk '/freq:/{printf "%sMHz ", $2}' || true)"
                          link_count="$(iw dev "$WIFI_IF" link 2>/dev/null | grep -c 'freq:' || true)"

                          echo "Profile   : $profile (platform=$plat, gov=$gov, epp=$epp)"
                          echo "Turbo     : $([ "$turbo" = "1" ] && echo "OFF (no_turbo=1)" || echo "ON (no_turbo=$turbo)")"
                          echo "Wi-Fi     : $conn | band=$band | power_save=$ps | disable_11be=$d11be"
                          echo "MLD links : $link_count active''${links:+ ($links)}"
                          echo "Display   : ''${DISPLAY_OUT} ($(current_refresh))"
                          echo "Battery   : $status%"

                          if [ "$samples" -gt 1 ]; then
                            local i sum=0 csum=0 v c w avg_c
                            for i in $(seq 1 "$samples"); do
                              v="$(cat "$BAT_PATH/voltage_now")"
                              c="$(cat "$BAT_PATH/current_now")"
                              w="$(awk -v v="$v" -v c="$c" 'BEGIN { printf "%.4f", (v*c)/1e12 }')"
                              sum="$(awk -v s="$sum" -v w="$w" 'BEGIN { printf "%.4f", s+w }')"
                              csum=$((csum + c))
                              printf "Power [%d/%d]: %s\n" "$i" "$samples" "$(read_watts)"
                              [ "$i" -lt "$samples" ] && sleep 1
                            done
                            avg_c=$((csum / samples))
                            awk -v s="$sum" -v n="$samples" 'BEGIN { printf "Average   : %.2f W\n", s/n }'
                            echo "Est. time : $(format_eta "$bat_status" "$avg_c")"
                          else
                            echo "Power     : $(read_watts)"
                            echo "Est. time : $(format_eta "$bat_status" "$(cat "$BAT_PATH/current_now" 2>/dev/null || echo 0)")"
                          fi
                        }

                        usage() {
                          cat <<'EOF'
            Usage: power-mode [command] [options]

            Commands:
              status [--avg N]     Show current mode, Wi-Fi MLO links, and live watts (default)
              watch                Live status + watt draw readout every 2s
              ultra | saver        power-saver profile, no_turbo=1, Wi-Fi 5 GHz only, 60 Hz
              normal | balanced    balanced profile, no_turbo=0, Wi-Fi auto/MLO, 120 Hz
              perf | performance   performance profile, no_turbo=0, Wi-Fi auto/MLO, 120 Hz
              toggle               Toggle between ultra and normal
              wifi 5g              Pin active Wi-Fi connection to 5 GHz (band a)
              wifi mlo             Restore active Wi-Fi connection to auto / multi-band MLO
              wifi 11ax            Reload iwlwifi with disable_11be=1 (hard-disable Wi-Fi 7 MLO)
              wifi 11be            Reload iwlwifi with disable_11be=0 (re-enable Wi-Fi 7 MLO)

            Options:
              --hard-wifi          With ultra/normal/perf/toggle, also reload iwlwifi
                                   to toggle disable_11be (briefly disconnects Wi-Fi)
              --no-sudo            Skip privileged operations (for KDE PowerDevil hooks)
            EOF
                        }

                        hard_wifi=0
                        no_sudo=0
                        cmd="status"
                        arg=""
                        avg_samples=1

                        while [ "$#" -gt 0 ]; do
                          case "$1" in
                            --hard-wifi) hard_wifi=1 ;;
                            --no-sudo) no_sudo=1 ;;
                            --avg)
                              shift
                              avg_samples="''${1:-3}"
                              ;;
                            -h|--help|help)
                              usage
                              exit 0
                              ;;
                            *)
                              if [ "$cmd" = "status" ] && [ -z "$arg" ]; then
                                cmd="$1"
                              elif [ -z "$arg" ]; then
                                arg="$1"
                              else
                                echo "Unknown argument: $1" >&2
                                usage >&2
                                exit 1
                              fi
                              ;;
                          esac
                          shift
                        done

                        check_mld_after_5g() {
                          local link_count
                          link_count="$(iw dev "$WIFI_IF" link 2>/dev/null | grep -c 'freq:' || true)"
                          if [ "$link_count" -gt 1 ]; then
                            echo "Note: $link_count MLD links are still active despite band=a. Use --hard-wifi or 'power-mode wifi 11ax' to fully disable Wi-Fi 7 MLO."
                          fi
                        }

                        case "$cmd" in
                          status)
                            show_status "$avg_samples"
                            ;;
                          watch)
                            while true; do
                              clear
                              show_status 1
                              sleep 2
                            done
                            ;;
                          ultra|saver)
                            powerprofilesctl set power-saver
                            set_no_turbo 1
                            set_refresh 60
                            if [ "$hard_wifi" -eq 1 ]; then
                              reload_wifi_11be 1
                            else
                              set_wifi_band 5g
                              if [ "$no_sudo" -eq 0 ]; then
                                sleep 2
                                check_mld_after_5g
                              fi
                            fi
                            if [ "$no_sudo" -eq 0 ]; then
                              show_status 3
                            else
                              show_status 1
                            fi
                            ;;
                          normal|balanced)
                            powerprofilesctl set balanced
                            set_no_turbo 0
                            set_refresh 120
                            if [ "$hard_wifi" -eq 1 ]; then
                              reload_wifi_11be 0
                            fi
                            set_wifi_band mlo
                            if [ "$no_sudo" -eq 0 ]; then
                              sleep 2
                              show_status 3
                            else
                              show_status 1
                            fi
                            ;;
                          perf|performance)
                            powerprofilesctl set performance
                            set_no_turbo 0
                            set_refresh 120
                            if [ "$hard_wifi" -eq 1 ]; then
                              reload_wifi_11be 0
                            fi
                            set_wifi_band mlo
                            if [ "$no_sudo" -eq 0 ]; then
                              sleep 2
                              show_status 3
                            else
                              show_status 1
                            fi
                            ;;
                          toggle)
                            if [ "$(cat "$NO_TURBO_PATH" 2>/dev/null || echo 0)" = "1" ] || \
                               [ "$(powerprofilesctl get 2>/dev/null || echo balanced)" = "power-saver" ]; then
                              powerprofilesctl set balanced
                              set_no_turbo 0
                              set_refresh 120
                              if [ "$hard_wifi" -eq 1 ]; then
                                reload_wifi_11be 0
                              fi
                              set_wifi_band mlo
                            else
                              powerprofilesctl set power-saver
                              set_no_turbo 1
                              set_refresh 60
                              if [ "$hard_wifi" -eq 1 ]; then
                                reload_wifi_11be 1
                              else
                                set_wifi_band 5g
                                sleep 2
                                check_mld_after_5g
                              fi
                            fi
                            show_status 3
                            ;;
                          wifi)
                            case "$arg" in
                              5g) set_wifi_band 5g; sleep 2; check_mld_after_5g; show_status 1 ;;
                              mlo) set_wifi_band mlo; sleep 2; show_status 1 ;;
                              11ax) reload_wifi_11be 1; sleep 3; show_status 1 ;;
                              11be) reload_wifi_11be 0; sleep 3; show_status 1 ;;
                              *) echo "Usage: power-mode wifi {5g|mlo|11ax|11be}" >&2; exit 1 ;;
                            esac
                            ;;
                          *)
                            echo "Unknown command: $cmd" >&2
                            usage >&2
                            exit 1
                            ;;
                        esac
          '';
        };

        swapCapsEscScript = pkgs.writeShellApplication {
          name = "swap-caps-esc";
          runtimeInputs = [ pkgs.framework-tool ];
          text = ''
            # Framework Laptop 13 EC matrix:
            #   Caps Lock: row 4, col 4 (default scancode 0x0058)
            #   Escape:    row 7, col 5 (default scancode 0x0076)
            framework_tool --remap-key 4 4 0x0076
            framework_tool --remap-key 7 5 0x0058
          '';
        };
      in
      {
        imports = [
          inputs.nixos-hardware.nixosModules.framework-intel-core-ultra-series3
        ];
        environment.systemPackages = [
          powerModeScript
          swapCapsEscScript
        ];
        systemd.services.swap-caps-esc = {
          description = "Swap Caps Lock and Escape via framework_tool";
          wantedBy = [
            "multi-user.target"
            "hibernate.target"
            "suspend-then-hibernate.target"
            "hybrid-sleep.target"
          ];
          after = [
            "systemd-hibernate.service"
            "systemd-suspend-then-hibernate.service"
            "systemd-hybrid-sleep.service"
          ];
          serviceConfig = {
            Type = "oneshot";
            ExecStart = lib.getExe swapCapsEscScript;
          };
        };
        services.fwupd = {
          enable = true;
          extraRemotes = [ "lvfs-testing" ];
          uefiCapsuleSettings.DisableCapsuleUpdateOnDisk = true;
        };
        services.fprintd.enable = true;
        services.power-profiles-daemon.enable = true;
        services.thermald.enable = true;
        services.upower.enable = true;
        services.intel-lpmd.enable = true;
        hardware.graphics = {
          enable = true;
          extraPackages = with pkgs; [
            intel-media-driver # Broadwell+ VA-API driver
            vpl-gpu-rt # Intel Video Processing Library runtime for modern Arc/Xe GPUs
            intel-compute-runtime
          ];
        };
        boot.kernelPackages = pkgs.linuxPackages_latest;
        boot.resumeDevice = "/dev/disk/by-uuid/2eed4343-c14d-4785-9b47-f2889c3431e8";
        boot.kernelParams = [
          "pcie_aspm.policy=powersave"
          "resume_offset=533760"
        ];
        systemd.sleep.settings.Sleep = {
          AllowSuspendThenHibernate = "yes";
          HibernateDelaySec = "2h";
          HibernateOnACPower = "no";
        };
        services.logind.settings.Login = {
          HandleLidSwitch = "suspend-then-hibernate";
          HandleLidSwitchExternalPower = "suspend";
        };
        hardware.enableRedistributableFirmware = true;
      };

    homeManager =
      {
        lib,
        osConfig,
        pkgs,
        ...
      }:
      lib.mkIf osConfig.services.desktopManager.plasma6.enable {
        home.activation.configurePowerdevil = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
          rc="$HOME/.config/powerdevilrc"
          kwriteconfig6="${pkgs.kdePackages.kconfig}/bin/kwriteconfig6"

          $kwriteconfig6 --file "$rc" --group AC --group Performance --key PowerProfile performance
          $kwriteconfig6 --file "$rc" --group AC --group RunScript --key ProfileLoadCommand "/run/current-system/sw/bin/power-mode perf --no-sudo"

          $kwriteconfig6 --file "$rc" --group Battery --group Performance --key PowerProfile power-saver
          $kwriteconfig6 --file "$rc" --group Battery --group RunScript --key ProfileLoadCommand "/run/current-system/sw/bin/power-mode ultra --no-sudo"
          $kwriteconfig6 --file "$rc" --group Battery --group SuspendAndShutdown --key SleepMode 3

          $kwriteconfig6 --file "$rc" --group LowBattery --group RunScript --key ProfileLoadCommand "/run/current-system/sw/bin/power-mode ultra --no-sudo"
        '';
      };
  };
}
