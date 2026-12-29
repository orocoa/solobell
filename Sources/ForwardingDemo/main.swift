import ForwardingLogic

// No arguments, files, wall clock, device APIs, permissions or network.
let router = Forwarder()
guard let request = router.offer(at: 0), router.confirm(request, at: 1) else {
    fatalError("Expected a fresh simulated offer")
}
router.select([.alpha])
guard router.start() else { fatalError("Expected an enabled source") }

print("2  alpha badge 4 ->", router.observe(.badge(.alpha, count: 4), at: 2))
print("3  beta banner   ->", router.observe(.banner(.beta), at: 3))
print("4  alpha banner  ->", router.observe(.banner(.alpha), at: 4))
print("5  alpha badge 5 ->", router.observe(.badge(.alpha, count: 5), at: 5))
if let reminder = router.next(at: 6) {
    print("6  output        ->", reminder.source)
}
print("7  alpha banner  ->", router.observe(.banner(.alpha), at: 7))
print("19 after expiry  ->", router.next(at: 19) == nil ? "empty" : "pending")
router.revoke()
print("20 alpha banner  ->", router.observe(.banner(.alpha), at: 20))
