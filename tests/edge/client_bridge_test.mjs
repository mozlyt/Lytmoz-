// Client email bridge (26 Dec 2026): mail-in hands a client's signed email to their portal conversation,
// and client message emails carry a reply address. Pretend database and parser, no network.
// Run: node --experimental-strip-types --no-warnings tests/edge/client_bridge_test.mjs
import { handle, replyText, senderVerified } from "../../supabase/functions/mail-in/inbound.ts";
import { sendBody } from "../../supabase/functions/mail/mail.ts";
let pass = 0, fail = 0;
const ok = (name, cond, info = "") => { if (cond) pass++; else { fail++; console.log("FAIL", name, info); } };

ok("strips the quoted email", replyText("Thanks, that works.\n\nOn Fri, 26 Dec 2026 at 10:00, Lytmoz <info@lytmoz.com> wrote:\n> Your designs are ready") === "Thanks, that works.");
ok("drops > lines and phone footers", replyText("Yes please\n> old\nSent from my iPhone") === "Yes please");
ok("stops at Outlook's original message", replyText("Ok\n-----Original Message-----\nFrom: Lytmoz") === "Ok");
ok("keeps a plain email", replyText("Hello,\nI want to add a gig.") === "Hello,\nI want to add a gig.");

const gmail = [{ key: "authentication-results", value: "mx.cloudflare.net; dkim=pass header.d=gmail.com header.s=x; spf=pass; dmarc=pass header.from=gmail.com" }];
ok("signed gmail is verified", senderVerified(gmail, "abena@gmail.com"));
ok("someone else's signature is not", !senderVerified(gmail, "abena@client.com"));
ok("no results header, not verified", !senderVerified([], "abena@gmail.com"));
ok("failed dmarc is not verified", !senderVerified([{ key: "Authentication-Results", value: "dkim=fail; dmarc=fail header.from=gmail.com" }], "abena@gmail.com"));
ok("arc results count", senderVerified([{ key: "ARC-Authentication-Results", value: "i=1; dkim=pass header.d=client.com" }], "abena@client.com"));

ok("reply_to is sent to Resend", sendBody({ from: "Lytmoz <info@lytmoz.com>", to: ["a@b.com"], cc: [], subject: "s", text: "t", reply_to: "reply+abc@lytmoz.com" }).reply_to === "reply+abc@lytmoz.com");
ok("no reply_to unless given", !("reply_to" in sendBody({ from: "x", to: ["a@b.com"], cc: [], subject: "s", text: "t" })));

async function run(headers, bridgeThrows = false) {
  const calls = [];
  const req = new Request("https://x/mail-in", { method: "POST", headers: { "x-hq-key": "k", "x-hq-to": "reply+0123456789abcdef01234567@lytmoz.com", "x-hq-from": "abena@gmail.com" }, body: "raw email" });
  const res = await handle(req, {
    checkKey: async () => true,
    parse: async () => ({ headers, from: { address: "abena@gmail.com" }, to: [{ address: "reply+0123456789abcdef01234567@lytmoz.com" }], subject: "Re: New message", text: "Thanks!\n\nOn Fri, 26 Dec 2026, Lytmoz wrote:\n> hi" }),
    upload: async () => {}, store: async () => 1,
    bridge: async (...a) => { calls.push(a); if (bridgeThrows) throw new Error("db down"); },
  });
  return { res, calls };
}
{ const { res, calls } = await run(gmail); ok("signed reply is stored", res.status === 200); ok("and bridged with the new text only", calls.length === 1 && calls[0][2] === "Thanks!" && calls[0][1] === "abena@gmail.com", JSON.stringify(calls)); }
{ const { res, calls } = await run([]); ok("unsigned reply still stored", res.status === 200); ok("but not bridged", calls.length === 0); }
{ const { res } = await run(gmail, true); ok("a bridge failure never loses the email", res.status === 200); }

console.log(pass + " passed, " + fail + " failed"); if (fail) process.exit(1);
