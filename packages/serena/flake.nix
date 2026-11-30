{
  inputs.upstream.url = "github:oraios/serena";
  outputs = { upstream, ... }: {
    packages.x86_64-linux.default = upstream.packages.x86_64-linux.serena;
  };
}
