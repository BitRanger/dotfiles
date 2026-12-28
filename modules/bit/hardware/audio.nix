{
  bit.hardware.audio = {
    nixos =
      { pkgs, lib, ... }:
      let
        # Converted from EasyEffects speakers.json (Framework 13 Pro internal speakers)
        eqBands = [
          {
            freq = 29.952623;
            gain = -6.64;
            q = 1.504760;
          }
          {
            freq = 59.763340;
            gain = 2.03;
            q = 1.504760;
          }
          {
            freq = 119.243541;
            gain = 10.84;
            q = 1.504760;
          }
          {
            freq = 237.922143;
            gain = 0.50;
            q = 1.504760;
          }
          {
            freq = 474.717085;
            gain = -3.43;
            q = 1.504760;
          }
          {
            freq = 947.185110;
            gain = -4.26;
            q = 1.504760;
          }
          {
            freq = 1889.882756;
            gain = -11.97;
            q = 1.504760;
          }
          {
            freq = 3770.811843;
            gain = -13.60;
            q = 1.504760;
          }
          {
            freq = 7523.758768;
            gain = -0.53;
            q = 1.504760;
          }
          {
            freq = 15011.872336;
            gain = -3.80;
            q = 1.504760;
          }
        ];

        mkEqNodes =
          ch:
          lib.imap0 (i: b: {
            type = "builtin";
            name = "eq_${toString i}_${ch}";
            label = "bq_peaking";
            control = {
              "Freq" = b.freq;
              "Q" = b.q;
              "Gain" = b.gain;
            };
          }) eqBands;

        mkEqLinks =
          ch:
          lib.genList (i: {
            output = "eq_${toString i}_${ch}:Out";
            input = "eq_${toString (i + 1)}_${ch}:In";
          }) (builtins.length eqBands - 1);

        lastEqIdx = toString (builtins.length eqBands - 1);
      in
      {
        services.pipewire = {
          enable = true;
          pulse.enable = true;
          alsa.enable = true;
          alsa.support32Bit = true; # Required for Wine/FL Studio
          extraLv2Packages = with pkgs; [
            lsp-plugins
            calf
          ];

          extraConfig.pipewire."99-fw13pro-speakers" = {
            "context.modules" = [
              {
                name = "libpipewire-module-filter-chain";
                args = {
                  "node.description" = "Framework 13 Pro Speakers DSP";
                  "media.name" = "Framework 13 Pro Speakers DSP";
                  "audio.channels" = 2;
                  "audio.position" = [
                    "FL"
                    "FR"
                  ];
                  "filter.graph" = {
                    nodes =
                      (mkEqNodes "l")
                      ++ (mkEqNodes "r")
                      ++ [
                        # High-pass filter (120 Hz, 12 dB/oct Butterworth)
                        {
                          type = "builtin";
                          name = "hp_l";
                          label = "bq_highpass";
                          control = {
                            "Freq" = 120.0;
                            "Q" = 0.707107;
                          };
                        }
                        {
                          type = "builtin";
                          name = "hp_r";
                          label = "bq_highpass";
                          control = {
                            "Freq" = 120.0;
                            "Q" = 0.707107;
                          };
                        }
                        # Calf Bass Enhancer (+1 dB EQ output-gain folded into level_in)
                        # (exciter#0 skipped because amount = 0.0)
                        {
                          type = "lv2";
                          name = "bass_enhancer";
                          plugin = "http://calf.sourceforge.net/plugins/BassEnhancer";
                          control = {
                            "bypass" = 0.0;
                            "level_in" = 1.122018; # +1.0 dB from equalizer#0 output-gain
                            "level_out" = 1.0;
                            "amount" = 1.584893; # +4.0 dB
                            "drive" = 10.0;
                            "blend" = 0.0;
                            "freq" = 200.0;
                            "listen" = 0.0;
                            "floor_active" = 1.0;
                            "floor" = 10.0;
                          };
                        }
                        # LSP Multiband Compressor Stereo (bands 0..3 active; bands 4..7 disabled)
                        # FFT graphs disabled to avoid wasted CPU in headless PipeWire
                        {
                          type = "lv2";
                          name = "mb_comp";
                          plugin = "http://lsp-plug.in/plugins/lv2/mb_compressor_stereo";
                          control = {
                            "enabled" = 1.0;
                            "mode" = 1.0; # Modern
                            "g_in" = 1.0;
                            "g_out" = 1.0;
                            "g_dry" = 0.0; # -80.01 dB
                            "g_wet" = 1.0; # 0.0 dB
                            "drywet" = 100.0;
                            "envb" = 0.0; # None
                            "ssplit" = 0.0;
                            "flt" = 0.0;
                            "showpmx" = 0.0;
                            "ife_l" = 0.0;
                            "ofe_l" = 0.0;
                            "ife_r" = 0.0;
                            "ofe_r" = 0.0;

                            # Crossover splits: 0-250 / 250-1250 / 1250-5000 / 5000-20000 Hz
                            "cbe_1" = 1.0;
                            "sf_1" = 250.0;
                            "cbe_2" = 1.0;
                            "sf_2" = 1250.0;
                            "cbe_3" = 1.0;
                            "sf_3" = 5000.0;
                            "cbe_4" = 0.0;
                            "cbe_5" = 0.0;
                            "cbe_6" = 0.0;
                            "cbe_7" = 0.0;

                            # Band 0 (0 - 250 Hz): thresh -16 dB, knee -12 dB, ratio 5, makeup +4 dB
                            "ce_0" = 1.0;
                            "cm_0" = 0.0; # Downward
                            "scs_0" = 0.0; # Middle
                            "sscs_0" = 0.0; # Left/Right
                            "scm_0" = 1.0; # RMS
                            "sla_0" = 0.0;
                            "scr_0" = 10.0;
                            "scp_0" = 1.0;
                            "sclc_0" = 0.0;
                            "schc_0" = 0.0;
                            "sclf_0" = 10.0;
                            "schf_0" = 500.0;
                            "bs_0" = 0.0;
                            "bm_0" = 0.0;
                            "al_0" = 0.158489;
                            "at_0" = 150.0;
                            "rrl_0" = 0.0;
                            "rt_0" = 300.0;
                            "ht_0" = 0.0;
                            "cr_0" = 5.0;
                            "kn_0" = 0.251189;
                            "bth_0" = 0.000251;
                            "bsa_0" = 1.995262;
                            "mk_0" = 1.584893;

                            # Band 1 (250 - 1250 Hz): thresh -24 dB, knee -9 dB, ratio 3, makeup +1 dB
                            "ce_1" = 1.0;
                            "cm_1" = 0.0;
                            "scs_1" = 0.0;
                            "sscs_1" = 0.0;
                            "scm_1" = 1.0;
                            "sla_1" = 0.0;
                            "scr_1" = 10.0;
                            "scp_1" = 1.0;
                            "sclc_1" = 0.0;
                            "schc_1" = 0.0;
                            "sclf_1" = 500.0;
                            "schf_1" = 1000.0;
                            "bs_1" = 0.0;
                            "bm_1" = 0.0;
                            "al_1" = 0.063096;
                            "at_1" = 150.0;
                            "rrl_1" = 0.0;
                            "rt_1" = 200.0;
                            "ht_1" = 0.0;
                            "cr_1" = 3.0;
                            "kn_1" = 0.354813;
                            "bth_1" = 0.000251;
                            "bsa_1" = 1.995262;
                            "mk_1" = 1.122018;

                            # Band 2 (1250 - 5000 Hz): thresh -12 dB, knee -9 dB, ratio 3, makeup +5 dB
                            "ce_2" = 1.0;
                            "cm_2" = 0.0;
                            "scs_2" = 0.0;
                            "sscs_2" = 0.0;
                            "scm_2" = 1.0;
                            "sla_2" = 0.0;
                            "scr_2" = 10.0;
                            "scp_2" = 1.0;
                            "sclc_2" = 0.0;
                            "schc_2" = 0.0;
                            "sclf_2" = 1000.0;
                            "schf_2" = 2000.0;
                            "bs_2" = 0.0;
                            "bm_2" = 0.0;
                            "al_2" = 0.251189;
                            "at_2" = 100.0;
                            "rrl_2" = 0.0;
                            "rt_2" = 150.0;
                            "ht_2" = 0.0;
                            "cr_2" = 3.0;
                            "kn_2" = 0.354813;
                            "bth_2" = 0.000251;
                            "bsa_2" = 1.995262;
                            "mk_2" = 1.778279;

                            # Band 3 (5000 - 20000 Hz): thresh -24 dB, knee -9 dB, ratio 4, makeup +5 dB
                            "ce_3" = 1.0;
                            "cm_3" = 0.0;
                            "scs_3" = 0.0;
                            "sscs_3" = 0.0;
                            "scm_3" = 1.0;
                            "sla_3" = 0.0;
                            "scr_3" = 10.0;
                            "scp_3" = 1.0;
                            "sclc_3" = 0.0;
                            "schc_3" = 0.0;
                            "sclf_3" = 2000.0;
                            "schf_3" = 4000.0;
                            "bs_3" = 0.0;
                            "bm_3" = 0.0;
                            "al_3" = 0.063096;
                            "at_3" = 80.0;
                            "rrl_3" = 0.0;
                            "rt_3" = 120.0;
                            "ht_3" = 0.0;
                            "cr_3" = 4.0;
                            "kn_3" = 0.354813;
                            "bth_3" = 0.000251;
                            "bsa_3" = 1.995262;
                            "mk_3" = 1.778279;
                          };
                        }
                        # Calf Stereo Tools (stereo-base 0.3)
                        {
                          type = "lv2";
                          name = "stereo_tools";
                          plugin = "http://calf.sourceforge.net/plugins/StereoTools";
                          control = {
                            "bypass" = 0.0;
                            "level_in" = 1.0;
                            "level_out" = 1.0;
                            "balance_in" = 0.0;
                            "balance_out" = 0.0;
                            "softclip" = 0.0;
                            "mode" = 0.0; # LR > LR
                            "slev" = 1.0;
                            "sbal" = 0.0;
                            "mlev" = 1.0;
                            "mpan" = 0.0;
                            "stereo_base" = 0.3;
                            "delay" = 0.0;
                            "sc_level" = 1.0;
                            "stereo_phase" = 0.0;
                          };
                        }
                        # LSP Limiter Stereo (input -2 dB, thresh 0 dB, Herm Thin, no oversampling)
                        {
                          type = "lv2";
                          name = "limiter";
                          plugin = "http://lsp-plug.in/plugins/lv2/limiter_stereo";
                          control = {
                            "enabled" = 1.0;
                            "g_in" = 0.794328; # -2.0 dB
                            "g_out" = 1.0;
                            "scp" = 1.0;
                            "alr" = 0.0;
                            "alr_at" = 5.0;
                            "alr_rt" = 50.0;
                            "mode" = 0.0; # Herm Thin
                            "th" = 1.0; # 0.0 dB
                            "boost" = 1.0;
                            "lk" = 4.0;
                            "at" = 2.0;
                            "rt" = 8.0;
                            "ovs" = 0.0; # None
                            "dith" = 0.0; # None
                            "extsc" = 0.0;
                            "slink" = 100.0;
                            "pause" = 1.0;
                            "showpmx" = 0.0;
                            "igv_l" = 0.0;
                            "ogv_l" = 0.0;
                            "scgv_l" = 0.0;
                            "grgv_l" = 0.0;
                            "igv_r" = 0.0;
                            "ogv_r" = 0.0;
                            "scgv_r" = 0.0;
                            "grgv_r" = 0.0;
                          };
                        }
                      ];

                    links =
                      (mkEqLinks "l")
                      ++ (mkEqLinks "r")
                      ++ [
                        {
                          output = "eq_${lastEqIdx}_l:Out";
                          input = "hp_l:In";
                        }
                        {
                          output = "eq_${lastEqIdx}_r:Out";
                          input = "hp_r:In";
                        }
                        {
                          output = "hp_l:Out";
                          input = "bass_enhancer:in_l";
                        }
                        {
                          output = "hp_r:Out";
                          input = "bass_enhancer:in_r";
                        }
                        {
                          output = "bass_enhancer:out_l";
                          input = "mb_comp:in_l";
                        }
                        {
                          output = "bass_enhancer:out_r";
                          input = "mb_comp:in_r";
                        }
                        {
                          output = "mb_comp:out_l";
                          input = "stereo_tools:in_l";
                        }
                        {
                          output = "mb_comp:out_r";
                          input = "stereo_tools:in_r";
                        }
                        {
                          output = "stereo_tools:out_l";
                          input = "limiter:in_l";
                        }
                        {
                          output = "stereo_tools:out_r";
                          input = "limiter:in_r";
                        }
                      ];

                    inputs = [
                      "eq_0_l:In"
                      "eq_0_r:In"
                    ];
                    outputs = [
                      "limiter:out_l"
                      "limiter:out_r"
                    ];
                  };
                  "capture.props" = {
                    "node.name" = "effect_input.fw13pro-speakers";
                    "media.class" = "Audio/Sink";
                    "filter.smart" = true;
                    "filter.smart.name" = "fw13pro-speakers";
                    "filter.smart.target" = {
                      "node.name" = "alsa_output.pci-0000_00_1f.3.analog-stereo";
                    };
                  };
                  "playback.props" = {
                    "node.name" = "effect_output.fw13pro-speakers";
                    "node.passive" = true;
                  };
                };
              }
            ];
          };
        };
        programs.dconf.enable = true;
      };
    homeManager = {
      services.easyeffects = {
        enable = false;
      };
    };
  };
}
