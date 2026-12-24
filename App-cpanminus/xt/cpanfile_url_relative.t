use strict;
use Test::More;
use lib ".";
use xt::Run;
use Cwd ();
use File::Temp qw(tempdir);

# a cpanfile url can be a file: URI with a path relative to the cpanfile,
# file:patches/x.tar.gz; file:/abs/path is absolute
my $src = Cwd::abs_path("testdist/CPAN-Dummy-Test-PP");

sub project {
    my $project = Cwd::abs_path(tempdir(CLEANUP => 1));
    mkdir "$project/patches";
    mkdir "$project/build";
    my $dist = "$project/build/CPAN-Dummy-Test-PP-0.01";
    system("cp", "-R", $src, $dist) == 0 or die;
    system("tar", "-C", "$project/build", "-czf", "$project/patches/CPAN-Dummy-Test-PP-0.01.tar.gz",
        map "CPAN-Dummy-Test-PP-0.01/$_", qw(Makefile.PL META.json lib)) == 0 or die;
    $project;
}

sub cpanfile {
    my($project, $url) = @_;
    open my $fh, ">", "$project/cpanfile" or die;
    print $fh "requires 'CPAN::Dummy::Test::PP', url => '$url';\n";
    close $fh;
}

for my $form ("file:patches/", "file:/abs/") {
    my $project = project();
    my $tarball = "$project/patches/CPAN-Dummy-Test-PP-0.01.tar.gz";
    my $url = $form eq "file:/abs/" ? "file:$tarball" : "file:patches/CPAN-Dummy-Test-PP-0.01.tar.gz";
    cpanfile($project, $url);

    # cpanm runs from App-cpanminus, not from the project
    run "-L", "$project/local", "--installdeps", $project;
    like last_build_log, qr/installed CPAN-Dummy-Test-PP-0\.01/, $form;
    like last_build_log, qr!Fetching \Qfile://$tarball\E!, "$form resolves to the tarball";
}

subtest 'a plain path is not a url' => sub {
    my $project = project();
    cpanfile($project, "patches/CPAN-Dummy-Test-PP-0.01.tar.gz");

    run "-L", "$project/local", "--installdeps", $project;
    unlike last_build_log, qr/installed CPAN-Dummy-Test-PP-0\.01/;
    unlike last_build_log, qr!Fetching file://!;
};

done_testing;
