@MainActor
func renderStatus() {}

func updateStatus() async {
    await renderStatus()
}
