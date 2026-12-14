---
title: Privacy Policy
lang: en
---

# Privacy Policy

[日本語](./PrivacyPolicy-ja)

This is an English translation of the Japanese Privacy Policy ([プライバシーポリシー](./PrivacyPolicy-ja)). The Japanese version is the official one. If the two versions differ, the Japanese version prevails.

bannzai (the "Provider") sets out this Privacy Policy (this "Policy") for how user information, including personal information about users, is handled in the service "{{ site.title_en }}" (in Japanese, "{{ site.title }}") offered by the Provider (the "Service").

## Information the Service handles

In this Policy, "User Information" means information that identifies a user, records of activity on communication services, and other information generated or stored in relation to a user or a user's device that the Service handles under this Policy.

### Photos in the photo library

When a user starts a recap in the app and grants access to photos, the Service handles the photos taken this year in the photo library on the user's device. Photos may show not only the user but also third parties, such as people who were present.

- Narrowing down candidates (on the device): The app selects candidate photos for evaluation on the device, using each photo's date and time, favorite mark and type (such as whether it is a screenshot), together with a quality score and information about similar photos that the app computes from the photo's content on the device. The information computed from photo content is used only to select candidates. It is not sent off the device and is not stored
- Evaluation (sent to Apple's Private Cloud Compute): The app sends reduced-size images of the candidate photos, together with text instructing how to write the reviews, to Private Cloud Compute ("PCC") operated by Apple Inc., and receives a score, an award name and a review for each photo (an "Evaluation"). Only the candidate photos are sent (up to a few per month; if there are few photos from this year, all of them may become candidates)
- PCC is the only destination to which the app sends photos to have their content evaluated. **The app does not send photos or Evaluations to the Provider's servers or to AI services offered by any company other than Apple Inc.** The Provider cannot collect or view users' photos or Evaluations (the Service has no servers of its own)
- Apple Inc. describes how PCC handles data as follows (source: https://security.apple.com/blog/private-cloud-compute/ , checked on December 5, 2026. This describes requests from Apple Intelligence; the Provider has not found a description limited to requests from developers' apps)
  - "personal user data sent to PCC isn't accessible to anyone other than the user — not even to Apple."
  - "PCC deletes the user's data after fulfilling the request, and no user data is retained in any form after the response is returned."
- Apple Inc. has not published, in the documents the Provider has checked, the countries or regions where PCC servers are located. They may be located outside Japan
- After the evaluation, the app sends the award names and review texts of the highest-rated photos (not the photos themselves) to PCC, and receives a short text summing up the year
- The number of photos and the number of photos per month are counted on the device. They are not sent off the device
- Showing the people you were photographed with (on the device): The app detects faces in photos on the device, groups similar faces using a face recognition model bundled with the app, and shows the cropped faces side by side. This processing happens only on the device. Photos and face information are not sent off the device. So that the same photos are not checked again the next time the app is opened, the app stores the result for each photo (numbers describing the features of each face and where each face is in the photo, or, for a photo with no faces, the fact that it has none) in an area on the device that only the app can read. This stored face information is not sent off the device and is not included in iCloud backups. When a photo is deleted or edited, the result for that photo is discarded the next time the app checks the photos (when the app is opened with photo access still allowed). If you stop allowing photo access, you can delete it with "Delete saved face data" in Settings. Faces are never given names
- The app does not copy and store photos. It stores only the Evaluations, the text summing up the year, the order of photos the user chose, the face information described above, the photo library identifiers that point to those photos, and the date each photo with stored face information was last edited, in an area on the device that only the app can read
- Sharing: Only when the user performs a share action does the app export what is shown on screen (including photos) as an image or video and pass it to the device's share screen. The user chooses whom to share with and which app to use. The app itself never sends the exported file off the device. The exported image or video is deleted from the device when the share screen is closed (if the app quits while the share screen is open or while a video is being exported, it is deleted the next time the app starts)

### Location information in photos

The app uses the location information (latitude and longitude) recorded in photos to show the places you went.

- Locations are grouped on the device with nearby ones, and a few representative places are chosen for each month
- To show the place names of the chosen places, the app sends coordinates rounded to a precision of about 1 km to Apple Inc.'s map service, and receives place names such as the city or town. The app never sends the unrounded coordinates, the photos, or information that identifies the user for this purpose
- To convert coordinates to place names, the app uses a feature of Apple Inc.'s MapKit (MKReverseGeocodingRequest). This feature communicates with Apple Inc.'s map servers. In its developer documentation, Apple Inc. describes a MapKit error type as "The map server was unable to return the desired information." (source: https://developer.apple.com/documentation/mapkit/mkerror/serverfailure ) and says of place name conversion that "Geocoding requests are rate-limited for each app." (source: https://developer.apple.com/documentation/mapkit/converting-a-user-s-location-to-a-descriptive-placemark ) (both checked on December 7, 2026). The Provider has not been able to confirm, in the documents it has checked, how long Apple Inc. keeps the coordinates

### Information the Provider collects

The Service does not require account registration, and the Provider does not collect or keep users' personal information on servers. The Service does not deliver advertising, track activity, or send information for access analytics, and it does not include external tools (SDKs) for those purposes. Only when a user contacts the Provider by email or other means does the Provider use the contact details and the content of the inquiry to respond.

## Purposes of use

- To show the user the number of photos taken this year, the number per month, the places visited, the people photographed with, and the highlights and Evaluations
- To export what is shown on screen as an image or video when the user performs a share action
- To provide information about the Service and respond to inquiries
- To respond to acts that violate the Provider's terms, policies and the like concerning the Service
- To notify users of changes to the terms and the like concerning the Service

## Retention and deletion

- Evaluations are stored on the device until the user deletes them or chooses to start over. The user can delete Evaluations from the app's settings at any time. Evaluations are also deleted when the app is deleted from the device
- Face information is stored on the device until the user deletes it. The user can delete face information from the app's settings at any time (after it is deleted, the app checks the faces again the next time it checks the photos, which can be when you go back from Settings to the first screen). Face information is also deleted when the app is deleted from the device
- How long the images and text sent to PCC are kept is as described by Apple Inc. above. The Provider does not keep them
- The Provider does not keep the rounded coordinates sent to Apple Inc.'s map service. As stated above, the Provider has not been able to confirm how long Apple Inc. keeps them
- Contact details and content received in inquiries are deleted after the inquiry has been handled, once the period needed to keep a record of the response has passed

## Provision to third parties, including third parties in foreign countries

For evaluation, the Service sends reduced-size images of the candidate photos and the instruction text to PCC operated by Apple Inc. (United States). To show place names, it also sends coordinates rounded to a precision of about 1 km to the map service of Apple Inc. (United States). These are sent only when the user starts a recap in the app, and before the user starts, the app shows on screen that photos and information obtained from them are sent only to Apple Inc., with a link in the same place to this policy, which describes what is sent and where.

Apart from the above, the Provider will not provide personal information included in User Information to third parties (including those located outside Japan) without the user's prior consent, except in the following cases:

- When the Provider entrusts all or part of the handling of personal information to others within the scope necessary to achieve the purposes of use
- When personal information is provided as part of the succession of business due to a merger or other reasons
- When it is necessary to cooperate with a national agency, a local government, or a party entrusted by either of them in carrying out affairs prescribed by laws and regulations, and obtaining the user's consent is likely to interfere with carrying out those affairs
- Other cases permitted by the Act on the Protection of Personal Information (the "Personal Information Protection Act") or other laws and regulations

If, in the future, the Provider adds features that use off-device systems other than the above, it will clearly state in the app, in advance, the information to be sent, the destination and the purpose, obtain the user's consent, and then revise this Policy.

## Disclosure, correction, suspension of use and deletion of personal information

When a user requests disclosure, correction, suspension of use or deletion of personal information under the Personal Information Protection Act, the Provider will respond without delay after confirming that the request comes from the user themselves (if the personal information does not exist, the Provider will notify the user of that fact). This does not apply where the Provider has no obligation under the Personal Information Protection Act or other laws and regulations.

Evaluations and face information stored only on the device are not held by the Provider, so the user can erase them by operating the app or by deleting the app.

## Contact

For opinions, questions, complaints and other inquiries about the handling of User Information, please contact:

- bannzai.app@gmail.com

## Changes to this Policy

The Provider will change this Policy as needed. However, if a change to this Policy requires the user's consent under laws and regulations, the changed Policy applies only to users who have consented to the change in the manner specified by the Provider. When changing this Policy, the Provider will make the effective date and content of the changed Policy known, or notify users, by showing them in the app or by other appropriate means.

Established: December 6, 2026
Last revised: December 14, 2026
