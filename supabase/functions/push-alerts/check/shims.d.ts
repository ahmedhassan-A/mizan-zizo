// Check-only ambient shims for the Deno runtime and the npm: specifier tsc cannot resolve.
declare const Deno: {
  env: { get(name: string): string | undefined };
  serve(handler: (req: Request) => Promise<Response> | Response): void;
};
declare module "npm:@supabase/supabase-js@2.119.2" {
  export function createClient(url: string, key: string): any;
}
