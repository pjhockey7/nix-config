{ ... }: {
    programs.rofi = {
        enable = true;

        # home-manager folded the modeled options (font/location/modes) into
        # `settings`, which takes rofi's own native names and values — hence
        # the numeric location (0 = center) rather than the old "center".
        settings = {
            font = "Jetbrains Mono 12";
            location = 0;

            modes = [
                "drun"
            ];
        };

        theme = ./mytheme.rasi;
    };
}
