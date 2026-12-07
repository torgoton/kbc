// Configure your import map in config/importmap.rb. Read more: https://github.com/rails/importmap-rails
import "@hotwired/turbo-rails"
import "controllers"

// Sent when someone joins a table I opened: go to the game.
window.Turbo.StreamActions.redirect = function () {
  window.Turbo.visit(this.getAttribute("url"))
}

window.Turbo.StreamActions.play_sound = function () {
  window.SoundManager?.play(this.getAttribute("key"))
}

// The push service worker asking which page this window is on now.
navigator.serviceWorker?.addEventListener("message", ({ data, ports }) => {
  if (data === "where") ports[0].postMessage(window.location.pathname)
})

let fancyDanceInterval;

function stop_fancy_dance() {
  if (fancyDanceInterval) {
    window.clearInterval(fancyDanceInterval);
    fancyDanceInterval = undefined;
  }
}

function fancy_dance() {
  stop_fancy_dance();

  const fancy = document.getElementById('fancy-background');

  console.log('onpageshow', fancy);
  if (fancy) {
    const colors = ['#a52a2a', '#ffd700', 'darkorchid', 'chartreuse', '#444', 'forestgreen', 'royalblue', '#ff7310', '#ff10a3'];

    let cells = document.querySelectorAll('.fancy-hexfield div');
    cells.forEach((cell, index) => {
      cell.style.backgroundColor = colors[Math.floor(Math.random() * colors.length)];
    });

    fancyDanceInterval = window.setInterval(() => {
      cells[Math.floor(Math.random() * cells.length)].style.backgroundColor = colors[Math.floor(Math.random() * colors.length)];
      }
    , 100);
  }
}

document.addEventListener('turbo:before-render', stop_fancy_dance);
document.addEventListener('turbo:load', fancy_dance);

import "trix"
import "@rails/actiontext"
