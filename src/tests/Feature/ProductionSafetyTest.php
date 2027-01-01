<?php

namespace Tests\Feature;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class ProductionSafetyTest extends TestCase
{
    use RefreshDatabase;

    public function test_urls_are_https_behind_the_load_balancer(): void
    {
        $this->get('/', ['X-Forwarded-Proto' => 'https', 'X-Forwarded-Port' => '443'])->assertOk();

        $this->assertStringStartsWith('https://', url('/'));
    }

    public function test_production_seeding_requires_an_admin_password(): void
    {
        $this->app['env'] = 'production';
        config(['app.seed_admin_password' => null]);

        try {
            $this->artisan('db:seed', ['--force' => true])->run();
            $this->fail('パスワードなしで初期データが入りました。');
        } catch (\RuntimeException $e) {
            $this->assertStringContainsString('SEED_ADMIN_PASSWORD', $e->getMessage());
        }

        $this->assertSame(0, User::count());
    }

    public function test_production_seeding_does_not_use_known_passwords(): void
    {
        $this->app['env'] = 'production';
        config(['app.seed_admin_password' => 'from-secrets-manager']);

        $this->artisan('db:seed', ['--force' => true])->assertSuccessful();

        $admin = User::where('is_admin', true)->sole();
        $this->assertTrue(Hash::check('from-secrets-manager', $admin->password));
        $this->assertFalse(Hash::check('password', User::where('is_admin', false)->first()->password));
    }
}
