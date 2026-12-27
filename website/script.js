// Adds one visit and shows the total in the footer. If the API can't be reached,
// the footer and the note that mentions it stay hidden.
async function countVisit() {
  try {
    const response = await fetch("/api/visitors", {
      method: "POST",
      signal: AbortSignal.timeout(8000),
    });
    if (!response.ok) throw new Error(`status ${response.status}`);

    const { views } = await response.json();
    if (!Number.isInteger(views)) throw new Error("no count in the response");

    document.getElementById("visitor-count").textContent = views.toLocaleString("en");
    document.querySelectorAll("[data-visits]").forEach((el) => { el.hidden = false; });
  } catch (error) {
    console.warn("Visitor counter unavailable:", error.message);
  }
}

countVisit();
