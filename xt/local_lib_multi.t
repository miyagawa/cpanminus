use strict;
use xt::Run;
use Test::More;
use local::lib ();

run '-Uf', 'Params::Util';

my $lib = "$ENV{PERL_CPANM_HOME}/perl5";

{
    local::lib->setup_local_lib_for("$lib-shadow");
    local::lib->setup_local_lib_for("$lib");

    # pinned: Sub-Exporter 0.991+ requires perl 5.12
    run 'RJBS/Sub-Exporter-0.990.tar.gz';
    unlike last_build_log, qr/Installing the dependencies failed.*Params::Util/;
    like last_build_log, qr!Installing .*$lib/lib!;
}

local::lib->deactivate($lib);
run 'Params::Util';

done_testing;

