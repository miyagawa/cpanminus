use strict;
use Test::More;
use xt::Run;
use File::Temp qw(tempdir);
use Config;
use App::cpanminus::script;

delete $ENV{PERL_CPANM_OPT};

sub app {
    my $app = App::cpanminus::script->new;
    $app->parse_options(@_, "Some::Module");
    $app->configure_mirrors;
    $app;
}

subtest 'built-in URLs use https' => sub {
    my $app = app();
    is $app->cpanmetadb_url, "https://cpanmetadb.plackperl.org/v1.0/";
    is_deeply $app->{mirrors}, [ "https://www.cpan.org" ];
    is $app->builtin_url("https://fastapi.metacpan.org/v1/download_url/"),
      "https://fastapi.metacpan.org/v1/download_url/";
};

subtest '--insecure uses http for built-in URLs' => sub {
    my $app = app("--insecure");
    is $app->cpanmetadb_url, "http://cpanmetadb.plackperl.org/v1.0/";
    is_deeply $app->{mirrors}, [ "http://www.cpan.org" ];
    is $app->builtin_url("https://backpan.perl.org"), "http://backpan.perl.org";
};

subtest 'URLs given by the user are kept as they are' => sub {
    my $app = app("--mirror", "http://cpan.example.com/", "--cpanmetadb", "http://meta.example.com/");
    is $app->cpanmetadb_url, "http://meta.example.com/";
    is_deeply $app->{mirrors}, [ "http://cpan.example.com" ];
    is $app->builtin_url("https://cpan.metacpan.org"), "https://cpan.metacpan.org",
      "an http mirror doesn't change the other built-in URLs";

    $app = app("--insecure", "--mirror", "https://cpan.example.com/");
    is_deeply $app->{mirrors}, [ "https://cpan.example.com" ];
};

subtest 'a module cpanmetadb does not know does not stop the run' => sub {
    my($out, $err, $exit) = run "--info", "Ghiberrish::Does::Not::Exist", "Try::Tiny";
    like $out, qr{/Try-Tiny-}, "the next module is still resolved";
    unlike $err, qr/TLS/;
    is $exit >> 8, 1;
};

my @backends = (
    [ LWP       => [] ],
    [ wget      => [ "--no-lwp" ] ],
    [ curl      => [ "--no-lwp", "--no-wget" ] ],
    [ HTTP_Tiny => [ "--no-lwp", "--no-wget", "--no-curl" ] ],
);

for my $backend (@backends) {
    my($name, $opts) = @$backend;
    subtest "$name rejects a bad certificate" => sub {
        my($out, $err) = run "-v", @$opts, "--info", "Try::Tiny";
        if ($name eq 'wget' && $err !~ /You have \S*wget/
            or $name eq 'curl' && $err !~ /You have \S*curl/
            or $name eq 'LWP' && $err !~ /You have LWP/) {
            plan skip_all => "$name is not available";
        }
        plan skip_all => "$name can't fetch over HTTPS here" unless $out =~ m{/Try-Tiny-};

        for my $host (qw( expired.badssl.com wrong.host.badssl.com self-signed.badssl.com )) {
            my($out, $err, $exit) = run_L @$opts, "https://$host/Foo-1.0.tar.gz";
            unlike $out, qr/Successfully installed/, $host;
            like $err, qr/TLS error fetching https:\/\/\Q$host\E/, "$host: TLS error";
            is $exit >> 8, 1, "$host: exit code";
        }
    };
}

subtest 'the TLS error masks passwords in the URL' => sub {
    my($out, $err) = run_L "https://user:sekrit\@expired.badssl.com/Foo-1.0.tar.gz";
    like $err, qr/TLS error fetching https:\/\/user:\*+\@expired/;
    unlike "$out$err", qr/sekrit/;
    my @advice = $err =~ /--insecure option/g;
    is scalar @advice, 1, "the advice is shown once";
};

subtest 'LWP checks hostnames when HTTPS_CA_FILE is set' => sub {
    plan skip_all => "LWP::Protocol::https and Mozilla::CA are not available"
      unless eval { require LWP::Protocol::https; LWP::Protocol::https->VERSION(6.06); require Mozilla::CA; 1 };

    local $ENV{HTTPS_CA_FILE} = Mozilla::CA::SSL_ca_file();
    my($out, $err) = run_L "-v", "https://wrong.host.badssl.com/Foo-1.0.tar.gz";
    like $err, qr/You have LWP/;
    like $err, qr/TLS error fetching/;
};

subtest 'LWP without LWP::Protocol::https is not used' => sub {
    plan skip_all => "LWP is not available"
      unless eval { require LWP::UserAgent; LWP::UserAgent->VERSION(6.06); 1 };

    my $dir = tempdir(CLEANUP => 1);
    mkdir "$dir/LWP"; mkdir "$dir/LWP/Protocol";
    open my $fh, ">", "$dir/LWP/Protocol/https.pm" or die $!;
    print $fh "die 'not installed';\n";
    close $fh;

    local $ENV{PERL5LIB} = join $Config{path_sep}, $dir, ($ENV{PERL5LIB} || ());
    my($out, $err) = run "-v", "--info", "Try::Tiny";
    unlike $err, qr/You have LWP/;
    like $out, qr{/Try-Tiny-};

    ($out, $err) = run "-v", "--insecure", "--mirror", "http://cpan.metacpan.org/", "--info", "Try::Tiny";
    unlike $err, qr/You have LWP/, "not with --insecure either";
};

done_testing;
