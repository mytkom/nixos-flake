# Claude Code CLI from the `claude-code-nix` flake input (sadjow/claude-code-nix).
# Update only this tool with: nix flake update claude-code-nix
{
  inputs,
  pkgs,
  ...
}: {
  programs.claude-code = {
    enable = true;
    package = inputs.claude-code-nix.packages.${pkgs.stdenv.hostPlatform.system}.claude-code;
  };
}
