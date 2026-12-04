// Minimale Typen für die TypeScript-Prüfung der Edge Functions ohne Deno und ohne Netz (scripts/check.mjs).
// Externe esm.sh-Module werden als `any` behandelt; geprüft wird der eigene Code (Syntax, Namen, Aufrufe).
declare module "https://esm.sh/*" {
  // Stripe: Default-Export ist Wert und Namespace (Stripe.Event, Stripe.Checkout.Session …).
  const Stripe: any;
  namespace Stripe {
    type Event = any; type Charge = any; type Invoice = any; type Subscription = any;
    namespace Checkout { type Session = any; }
  }
  export default Stripe;
  export const createClient: any;
}
declare namespace Deno {
  const env: { get(key: string): string | undefined };
  function serve(handler: (req: Request) => Response | Promise<Response>): unknown;
  function serve(options: Record<string, unknown>, handler: (req: Request) => Response | Promise<Response>): unknown;
}
