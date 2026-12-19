// Configure your import map in config/importmap.rb. Read more: https://github.com/rails/importmap-rails
import "@hotwired/turbo-rails"
import "controllers"

// Clicking a citation badge in an answer opens the source it points to.
document.addEventListener("click", (event) => {
  const link = event.target.closest("a.cite[href^='#']")
  const details = link && document.querySelector(`${link.hash} > details`)
  if (details) details.open = true
})
