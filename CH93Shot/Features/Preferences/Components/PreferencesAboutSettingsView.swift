//
//  PreferencesAboutSettingsView.swift
//  CH93Shot
//
//  Clean card-based About tab.
//

import AppKit
import SwiftUI

struct AboutSettingsView: View {
  private var appVersion: String {
    let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
    return "CH93 Shot \(version) (\(build))"
  }

  var body: some View {
    GeometryReader { proxy in
      ScrollView {
        VStack(spacing: 20) {
          heroSection
          attributionCard
          linksCard
          Spacer(minLength: 24)
        }
        .frame(maxWidth: .infinity, minHeight: proxy.size.height)
        .padding(.horizontal, 28)
        .padding(.top, 28)
        .padding(.bottom, 28)
      }
    }
  }

  // MARK: - Hero Section

  private var heroSection: some View {
    VStack(spacing: 10) {
      Image(nsImage: NSApp.applicationIconImage)
        .resizable()
        .aspectRatio(contentMode: .fit)
        .frame(width: 96, height: 96)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous)) // radius-lint:allow — clips the app icon bitmap; matches the icon's own corner
        .shadow(color: Color.black.opacity(0.18), radius: 14, x: 0, y: 6)
        .shadow(color: Color.black.opacity(0.06), radius: 3, x: 0, y: 1)

      VStack(spacing: 3) {
        Text(verbatim: "CH93 Shot")
          .font(.system(size: 24, weight: .bold, design: .rounded))
          .foregroundStyle(Color.primary)

        Text(L10n.PreferencesAbout.appSubtitle)
          .font(.subheadline)
          .foregroundStyle(Color.secondary)
          .multilineTextAlignment(.center)
          .lineLimit(2)
          .frame(maxWidth: 420)
      }

      Text(appVersion)
        .font(.system(size: 11, weight: .regular))
        .foregroundStyle(Color.secondary)
        .padding(.top, 6)
    }
    .padding(.bottom, 4)
  }

  // MARK: - Attribution Card

  private var attributionCard: some View {
    VStack(spacing: 0) {
      HStack(alignment: .center) {
        Text(L10n.PreferencesAbout.madeBy)
          .font(.system(size: 13, weight: .regular))
          .foregroundStyle(Color.primary)

        Spacer()

        Link(destination: URL(string: "https://github.com/coreyhall93")!) {
          Text("Corey Hall")
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(Color.primary)
        }
        .buttonStyle(.plain)
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 12)

      divider

      HStack(alignment: .center) {
        Text("Forked from")
          .font(.system(size: 13, weight: .regular))
          .foregroundStyle(Color.primary)

        Spacer()

        Link(destination: URL(string: "https://github.com/duongductrong/Snapzy")!) {
          Text("Snapzy (Trong Duong & contributors)")
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(Color.primary)
        }
        .buttonStyle(.plain)
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 12)
    }
    .cardContainer(maxWidth: 480)
  }

  // MARK: - Links Card

  private var linksCard: some View {
    VStack(spacing: 0) {
      HStack(alignment: .top) {
        Text(L10n.PreferencesAbout.support)
          .font(.system(size: 13, weight: .regular))
          .foregroundStyle(Color.primary)

        Spacer(minLength: 20)

        VStack(alignment: .trailing, spacing: 8) {
          supportLink(title: L10n.PreferencesAbout.github, url: "https://github.com/coreyhall93/ch93-shot")
          supportLink(title: L10n.PreferencesAbout.reportBug, url: "https://github.com/coreyhall93/ch93-shot/issues")
        }
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 12)
    }
    .cardContainer(maxWidth: 480)
  }

  // MARK: - Helpers

  private var divider: some View {
    Rectangle()
      .fill(Color.primary.opacity(0.08))
      .frame(height: 0.5)
      .padding(.horizontal, 12)
  }

  private func supportLink(title: String, url: String) -> some View {
    Link(destination: URL(string: url)!) {
      HStack(spacing: 4) {
        Text(title)
          .font(.system(size: 13, weight: .medium))
          .foregroundStyle(Color.accentColor)

        Image(systemName: "arrow.up.right")
          .font(.system(size: 10, weight: .semibold))
          .foregroundStyle(Color.accentColor.opacity(0.8))
      }
    }
    .buttonStyle(.plain)
  }
}

private extension View {
  func cardContainer(maxWidth: CGFloat) -> some View {
    background {
      Radius.rect(Radius.card)
        .fill(Color.primary.opacity(0.04))
    }
    .clipShape(Radius.rect(Radius.card))
    .frame(maxWidth: maxWidth)
  }
}

#Preview {
  AboutSettingsView()
    .frame(width: 700, height: 600)
}
